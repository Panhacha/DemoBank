import React, { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { isSupabaseConfigured, supabase } from './supabase';

export interface AdminProfile {
  id: string;
  email: string;
  full_name: string;
  role: 'admin' | 'super_admin';
  created_at: string;
}

interface AdminAuthContextValue {
  admin: AdminProfile | null;
  loading: boolean;
  error: string | null;
  signIn: (email: string, password: string) => Promise<void>;
  signOut: () => Promise<void>;
  clearError: () => void;
}

const AdminAuthContext = createContext<AdminAuthContextValue | undefined>(undefined);

export function AdminAuthProvider({ children }: { children: React.ReactNode }) {
  const [admin, setAdmin] = useState<AdminProfile | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const verifyAdminSession = useCallback(async () => {
    if (!isSupabaseConfigured) {
      setAdmin(null);
      setLoading(false);
      return;
    }

    try {
      const { data: sessionData } = await supabase.auth.getSession();
      if (!sessionData.session) {
        setAdmin(null);
        setLoading(false);
        return;
      }

      const { data, error: rpcError } = await supabase.rpc('admin_get_session');
      if (rpcError || !data) {
        // Non-admin user or missing RBAC migration
        await supabase.auth.signOut();
        setAdmin(null);
        const msg = rpcError?.message ?? '';
        if (msg.includes('FORBIDDEN_ADMIN_ONLY')) {
          setError('FORBIDDEN_ADMIN_ONLY');
        } else if (msg.includes('admin_get_session')) {
          setError('MIGRATION_MISSING');
        } else {
          setError(msg || 'UNAUTHORIZED');
        }
      } else {
        setAdmin(data as AdminProfile);
        setError(null);
      }
    } catch (e) {
      setAdmin(null);
      setError(e instanceof Error ? e.message : 'UNKNOWN_ERROR');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    verifyAdminSession();

    const { data: listener } = supabase.auth.onAuthStateChange((event) => {
      if (event === 'SIGNED_OUT') {
        setAdmin(null);
        setLoading(false);
      } else if (event === 'SIGNED_IN' || event === 'TOKEN_REFRESHED') {
        verifyAdminSession();
      }
    });

    return () => listener.subscription.unsubscribe();
  }, [verifyAdminSession]);

  const signIn = async (email: string, password: string) => {
    setError(null);
    const { error: signInErr } = await supabase.auth.signInWithPassword({
      email: email.trim(),
      password,
    });

    if (signInErr) {
      setError(signInErr.message);
      throw signInErr;
    }

    await verifyAdminSession();
  };

  const signOut = async () => {
    await supabase.auth.signOut();
    setAdmin(null);
    setError(null);
  };

  const clearError = () => setError(null);

  return (
    <AdminAuthContext.Provider
      value={{ admin, loading, error, signIn, signOut, clearError }}
    >
      {children}
    </AdminAuthContext.Provider>
  );
}

export function useAdminAuth() {
  const ctx = useContext(AdminAuthContext);
  if (!ctx) {
    throw new Error('useAdminAuth must be used inside AdminAuthProvider');
  }
  return ctx;
}

