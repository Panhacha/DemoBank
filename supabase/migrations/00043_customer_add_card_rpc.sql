-- ============================================================================
-- 00043_customer_add_card_rpc.sql
-- Allows authenticated customers to add/issue a card from the mobile app
-- after confirming with their 6-digit PIN.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.customer_issue_card(
  p_card_brand text DEFAULT 'VISA',
  p_card_label text DEFAULT 'Virtual Visa Card',
  p_card_type text DEFAULT 'virtual',
  p_card_last4 text DEFAULT NULL,
  p_spending_limit_usd numeric DEFAULT 2500.00
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_brand text := upper(COALESCE(NULLIF(trim(p_card_brand), ''), 'VISA'));
  v_type text := lower(COALESCE(NULLIF(trim(p_card_type), ''), 'virtual'));
  v_label text := COALESCE(NULLIF(trim(p_card_label), ''), 'Virtual ' || v_brand || ' Card');
  v_last4 text := CASE
    WHEN COALESCE(trim(p_card_last4), '') ~ '^[0-9]{4}$' THEN trim(p_card_last4)
    ELSE lpad((1000 + floor(random() * 9000))::int::text, 4, '0')
  END;
  v_limit numeric := LEAST(GREATEST(COALESCE(p_spending_limit_usd, 2500.00), 100), 10000);
  v_holder text;
  v_account_id uuid;
  v_account_no text;
  v_card_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  IF v_brand NOT IN ('VISA', 'MASTERCARD', 'CSS') THEN
    v_brand := 'VISA';
  END IF;
  IF v_type NOT IN ('virtual', 'physical') THEN
    v_type := 'virtual';
  END IF;

  SELECT COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'DEMO USER')
  INTO v_holder
  FROM public.profiles p
  WHERE p.id = v_uid
  LIMIT 1;

  SELECT a.id, COALESCE(to_jsonb(a)->>'account_number', a.account_no)
  INTO v_account_id, v_account_no
  FROM public.accounts a
  WHERE a.user_id = v_uid
    AND COALESCE(a.status, 'active') = 'active'
  ORDER BY COALESCE(a.is_primary, false) DESC, a.created_at ASC
  LIMIT 1;

  INSERT INTO public.bank_cards (
    user_id,
    account_id,
    card_label,
    card_brand,
    card_type,
    card_last4,
    expiry_month,
    expiry_year,
    spending_limit_usd,
    online_payments_enabled,
    international_enabled,
    status,
    frozen_reason
  ) VALUES (
    v_uid,
    v_account_id,
    v_label,
    v_brand,
    v_type,
    v_last4,
    EXTRACT(MONTH FROM now())::smallint,
    (EXTRACT(YEAR FROM now())::int + 4)::smallint,
    v_limit,
    true,
    true,
    'active',
    NULL
  )
  RETURNING id INTO v_card_id;

  PERFORM public._emit_realtime_notification(
    p_user_id := v_uid,
    p_type := 'card_issued',
    p_title := v_brand || ' Card Added',
    p_body := format('Your %s •••• %s card has been added successfully.', v_brand, v_last4),
    p_category := 'security',
    p_priority := 'normal',
    p_related_entity_type := 'bank_cards',
    p_related_entity_id := v_card_id::text,
    p_params := jsonb_build_object('card_id', v_card_id, 'card_brand', v_brand, 'card_last4', v_last4)
  );

  RETURN jsonb_build_object(
    'id', v_card_id,
    'account_id', v_account_id,
    'account_no', v_account_no,
    'holder_name', COALESCE(v_holder, 'DEMO USER'),
    'card_label', v_label,
    'card_brand', v_brand,
    'card_type', v_type,
    'card_last4', v_last4,
    'expiry_month', EXTRACT(MONTH FROM now())::int,
    'expiry_year', (EXTRACT(YEAR FROM now())::int + 4),
    'spending_limit_usd', v_limit,
    'online_payments_enabled', true,
    'international_enabled', true,
    'status', 'active',
    'locked_by_admin', false,
    'frozen_reason', NULL
  );
END;
$$;

REVOKE ALL ON FUNCTION public.customer_issue_card(text, text, text, text, numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.customer_issue_card(text, text, text, text, numeric) TO authenticated;

