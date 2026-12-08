CREATE TABLE IF NOT EXISTS public.site_stats (
  key text PRIMARY KEY,
  value bigint NOT NULL CHECK (value >= 0)
);

INSERT INTO public.site_stats (key, value)
VALUES ('likes', 0)
ON CONFLICT (key) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.site_likes (
  visitor_id uuid NOT NULL,
  like_date date NOT NULL,
  slot smallint NOT NULL CHECK (slot BETWEEN 1 AND 10),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (visitor_id, like_date, slot)
);

CREATE TABLE IF NOT EXISTS public.guestbook (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 24),
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 500),
  color text NOT NULL CHECK (color IN ('pink', 'red', 'orange', 'yellow', 'white', 'blue', 'purple')),
  visitor_id uuid,
  message_date date NOT NULL DEFAULT ((now() AT TIME ZONE 'Asia/Shanghai')::date),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS guestbook_visitor_day_uidx
  ON public.guestbook (visitor_id, message_date);

CREATE INDEX IF NOT EXISTS guestbook_created_at_idx
  ON public.guestbook (created_at DESC);

ALTER TABLE public.site_stats ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.site_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.guestbook ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.get_site_likes()
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT value FROM public.site_stats WHERE key = 'likes';
$$;

CREATE OR REPLACE FUNCTION public.add_site_like(p_visitor_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_visitor uuid;
  v_today date := (now() AT TIME ZONE 'Asia/Shanghai')::date;
  v_slot smallint;
  v_used integer;
  v_total bigint;
BEGIN
  v_visitor := COALESCE(p_visitor_id, gen_random_uuid());

  SELECT s.slot INTO v_slot
  FROM generate_series(1, 10) AS s(slot)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.site_likes
    WHERE visitor_id = v_visitor AND like_date = v_today AND slot = s.slot
  )
  ORDER BY s.slot
  LIMIT 1;

  IF v_slot IS NULL THEN
    SELECT count(*) INTO v_used FROM public.site_likes
    WHERE visitor_id = v_visitor AND like_date = v_today;
    SELECT value INTO v_total FROM public.site_stats WHERE key = 'likes';
    RETURN jsonb_build_object('total', v_total, 'used', v_used, 'remaining', 0, 'allowed', false);
  END IF;

  INSERT INTO public.site_likes (visitor_id, like_date, slot)
  VALUES (v_visitor, v_today, v_slot)
  ON CONFLICT DO NOTHING;

  IF NOT FOUND THEN
    SELECT count(*) INTO v_used FROM public.site_likes
    WHERE visitor_id = v_visitor AND like_date = v_today;
    SELECT value INTO v_total FROM public.site_stats WHERE key = 'likes';
    RETURN jsonb_build_object('total', v_total, 'used', v_used, 'remaining', GREATEST(0, 10 - v_used), 'allowed', false);
  END IF;

  UPDATE public.site_stats SET value = value + 1 WHERE key = 'likes'
  RETURNING value INTO v_total;

  SELECT count(*) INTO v_used FROM public.site_likes
  WHERE visitor_id = v_visitor AND like_date = v_today;

  RETURN jsonb_build_object('total', v_total, 'used', v_used, 'remaining', 10 - v_used, 'allowed', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_guestbook(p_limit integer DEFAULT 80)
RETURNS TABLE (
  id bigint,
  name text,
  body text,
  color text,
  created_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT g.id, g.name, g.body, g.color, g.created_at
  FROM public.guestbook AS g
  ORDER BY g.created_at DESC, g.id DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 80), 1), 80);
$$;

DROP FUNCTION IF EXISTS public.add_guestbook_message(text, text, text);

CREATE OR REPLACE FUNCTION public.add_guestbook_message(
  p_visitor_id uuid DEFAULT NULL,
  p_name text DEFAULT NULL,
  p_body text DEFAULT NULL,
  p_color text DEFAULT 'pink'
)
RETURNS public.guestbook
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_name text := COALESCE(NULLIF(btrim(COALESCE(p_name, '')), ''), '匿名网友');
  v_body text := btrim(COALESCE(p_body, ''));
  v_color text := lower(COALESCE(NULLIF(btrim(p_color), ''), 'pink'));
  v_message public.guestbook;
BEGIN
  IF char_length(v_name) > 24 OR char_length(v_body) = 0 OR char_length(v_body) > 500 THEN
    RAISE EXCEPTION '名字最多 24 个字符，留言最多 500 个字符';
  END IF;

  IF v_color NOT IN ('pink', 'red', 'orange', 'yellow', 'white', 'blue', 'purple') THEN
    RAISE EXCEPTION '不支持这个粉笔颜色';
  END IF;

  IF p_visitor_id IS NULL THEN
    RAISE EXCEPTION '缺少访客标识，请刷新页面后再试';
  END IF;

  BEGIN
    INSERT INTO public.guestbook (visitor_id, name, body, color)
    VALUES (p_visitor_id, v_name, v_body, v_color)
    RETURNING * INTO v_message;
  EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION '今天已经留过言了，明天再来吧';
  END;

  RETURN v_message;
END;
$$;

REVOKE ALL ON public.site_stats FROM anon, authenticated;
REVOKE ALL ON public.site_likes FROM anon, authenticated;
REVOKE ALL ON public.guestbook FROM anon, authenticated;
REVOKE ALL ON FUNCTION public.get_site_likes() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.add_site_like(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_guestbook(integer) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.add_guestbook_message(uuid, text, text, text) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_site_likes() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.add_site_like(uuid) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_guestbook(integer) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.add_guestbook_message(uuid, text, text, text) TO anon, authenticated;
