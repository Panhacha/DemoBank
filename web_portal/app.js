import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const STORAGE_KEY = "demo_bank_portal_supabase_config";
const SESSION_TTL_SECONDS = 120;

const els = {
  errorBanner: document.getElementById("errorBanner"),
  qrView: document.getElementById("qrView"),
  signedInView: document.getElementById("signedInView"),
  statusPill: document.getElementById("statusPill"),
  statusText: document.getElementById("statusText"),
  qrCanvas: document.getElementById("qrCanvas"),
  qrExpiredOverlay: document.getElementById("qrExpiredOverlay"),
  countdownText: document.getElementById("countdownText"),
  payloadText: document.getElementById("payloadText"),
  copyPayloadBtn: document.getElementById("copyPayloadBtn"),
  refreshQrBtn: document.getElementById("refreshQrBtn"),
  overlayRefreshBtn: document.getElementById("overlayRefreshBtn"),
  signedInTitle: document.getElementById("signedInTitle"),
  metaUserName: document.getElementById("metaUserName"),
  metaToken: document.getElementById("metaToken"),
  signOutBtn: document.getElementById("signOutBtn"),
  toggleConfigBtn: document.getElementById("toggleConfigBtn"),
  configPanel: document.getElementById("configPanel"),
  supabaseUrlInput: document.getElementById("supabaseUrlInput"),
  supabaseAnonInput: document.getElementById("supabaseAnonInput"),
  saveConfigBtn: document.getElementById("saveConfigBtn"),
};

let supabase = null;
let activeChannel = null;
let countdownTimer = null;
let pollTimer = null;
let currentToken = null;
let currentExpiresAtMs = 0;

function loadConfig() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed?.supabaseUrl && parsed?.supabaseAnonKey) {
        return parsed;
      }
    }
  } catch (_) {
    // Ignore storage read errors and fall back to window config.
  }
  const cfg = window.DEMO_BANK_CONFIG || {};
  return {
    supabaseUrl: cfg.supabaseUrl || "",
    supabaseAnonKey: cfg.supabaseAnonKey || "",
  };
}

function showError(message) {
  els.errorBanner.textContent = message;
  els.errorBanner.classList.remove("hidden");
  setStatus("error", "Configuration or network error");
}

function clearError() {
  els.errorBanner.textContent = "";
  els.errorBanner.classList.add("hidden");
}

function setStatus(state, text) {
  els.statusPill.className = `status-pill ${state}`;
  els.statusText.textContent = text;
}

function generateToken() {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

function formatCountdown(secondsLeft) {
  const clamped = Math.max(0, Math.floor(secondsLeft));
  const mins = String(Math.floor(clamped / 60)).padStart(2, "0");
  const secs = String(clamped % 60).padStart(2, "0");
  return `${mins}:${secs}`;
}

function cleanupSessionListeners() {
  if (countdownTimer) {
    clearInterval(countdownTimer);
    countdownTimer = null;
  }
  if (pollTimer) {
    clearInterval(pollTimer);
    pollTimer = null;
  }
  if (activeChannel && supabase) {
    supabase.removeChannel(activeChannel);
    activeChannel = null;
  }
}

function showSignedIn(row) {
  cleanupSessionListeners();
  const displayName = row?.approved_by_name || "Demo User";
  els.signedInTitle.textContent = `Signed in as ${displayName}`;
  els.metaUserName.textContent = displayName;
  els.metaToken.textContent =
    currentToken && currentToken.length > 10
      ? `${currentToken.slice(0, 6)}...${currentToken.slice(-4)}`
      : currentToken || "-";

  els.qrView.classList.add("hidden");
  els.signedInView.classList.remove("hidden");
}

function markExpired() {
  cleanupSessionListeners();
  els.countdownText.textContent = "00:00";
  els.qrExpiredOverlay.classList.remove("hidden");
  setStatus("expired", "QR expired — generate a new code");
}

function renderQrCode(payload) {
  if (!window.QRCode || typeof window.QRCode.toCanvas !== "function") {
    showError("QRCode library failed to load. Check internet connection.");
    return;
  }
  window.QRCode.toCanvas(
    els.qrCanvas,
    payload,
    { width: 220, margin: 1, color: { dark: "#0b1116", light: "#ffffff" } },
    (err) => {
      if (err) {
        showError(`Failed to render QR code: ${err.message}`);
      }
    }
  );
}

async function pollSessionStatus(token) {
  if (!supabase || currentToken !== token) return;
  const { data, error } = await supabase.rpc("get_qr_session_result", {
    p_token: token,
  });
  if (error || !Array.isArray(data) || data.length === 0) return;

  const row = data[0];
  if (row.status === "approved") {
    showSignedIn(row);
  } else if (row.status === "expired") {
    markExpired();
  }
}

async function startNewQrSession() {
  clearError();
  cleanupSessionListeners();

  els.signedInView.classList.add("hidden");
  els.qrView.classList.remove("hidden");
  els.qrExpiredOverlay.classList.add("hidden");

  if (!supabase) {
    showError(
      "Missing Supabase URL or Anon Key. Add web_portal/config.js or click 'Supabase Config'."
    );
    els.configPanel.classList.remove("hidden");
    return;
  }

  setStatus("", "Creating QR session...");

  const token = generateToken();
  currentToken = token;
  const expiresAtIso = new Date(
    Date.now() + SESSION_TTL_SECONDS * 1000
  ).toISOString();
  currentExpiresAtMs = Date.parse(expiresAtIso);

  const { error } = await supabase.from("qr_sessions").insert({
    token,
    status: "pending",
    expires_at: expiresAtIso,
  });

  if (error) {
    showError(`Could not create qr_sessions row: ${error.message}`);
    return;
  }

  const deepLinkPayload = `demobank://qr-login?token=${token}`;
  els.payloadText.textContent = deepLinkPayload;
  renderQrCode(deepLinkPayload);
  setStatus("", "Waiting for mobile approval...");

  // Start 1s countdown clock
  els.countdownText.textContent = formatCountdown(SESSION_TTL_SECONDS);
  countdownTimer = setInterval(() => {
    const secondsLeft = Math.ceil((currentExpiresAtMs - Date.now()) / 1000);
    if (secondsLeft <= 0) {
      markExpired();
    } else {
      els.countdownText.textContent = formatCountdown(secondsLeft);
    }
  }, 500);

  // Subscribe to Supabase Realtime updates for this token
  activeChannel = supabase
    .channel(`qr-login-${token}`)
    .on(
      "postgres_changes",
      {
        event: "UPDATE",
        schema: "public",
        table: "qr_sessions",
        filter: `token=eq.${token}`,
      },
      (payload) => {
        const updated = payload.new;
        if (!updated) return;
        if (updated.status === "approved") {
          showSignedIn(updated);
        } else if (updated.status === "expired") {
          markExpired();
        }
      }
    )
    .subscribe();

  // Fallback polling in case Realtime WebSocket is delayed or filtered
  pollTimer = setInterval(() => pollSessionStatus(token), 2000);
}

function initSupabaseAndStart() {
  const cfg = loadConfig();
  els.supabaseUrlInput.value = cfg.supabaseUrl;
  els.supabaseAnonInput.value = cfg.supabaseAnonKey;

  if (
    cfg.supabaseUrl &&
    cfg.supabaseAnonKey &&
    !cfg.supabaseUrl.includes("your-project-ref")
  ) {
    supabase = createClient(cfg.supabaseUrl, cfg.supabaseAnonKey);
  } else {
    supabase = null;
  }

  startNewQrSession();
}

// Event listeners
els.refreshQrBtn.addEventListener("click", startNewQrSession);
els.overlayRefreshBtn.addEventListener("click", startNewQrSession);
els.signOutBtn.addEventListener("click", startNewQrSession);

els.copyPayloadBtn.addEventListener("click", async () => {
  const text = els.payloadText.textContent;
  try {
    await navigator.clipboard.writeText(text);
    els.copyPayloadBtn.textContent = "Copied!";
    setTimeout(() => {
      els.copyPayloadBtn.textContent = "Copy";
    }, 1500);
  } catch (_) {
    els.copyPayloadBtn.textContent = "Select & Copy";
  }
});

els.toggleConfigBtn.addEventListener("click", () => {
  els.configPanel.classList.toggle("hidden");
});

els.saveConfigBtn.addEventListener("click", () => {
  const supabaseUrl = els.supabaseUrlInput.value.trim();
  const supabaseAnonKey = els.supabaseAnonInput.value.trim();
  if (!supabaseUrl || !supabaseAnonKey) {
    showError("Both Supabase URL and Anon Key are required.");
    return;
  }
  localStorage.setItem(
    STORAGE_KEY,
    JSON.stringify({ supabaseUrl, supabaseAnonKey })
  );
  els.configPanel.classList.add("hidden");
  initSupabaseAndStart();
});

initSupabaseAndStart();

