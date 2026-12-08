-- 每位访客每天只能留言一条（按北京时间）。
-- 在 Supabase SQL Editor 中完整执行本文件。

ALTER TABLE public.guestbook
  ADD COLUMN IF NOT EXISTS visitor_id uuid,
  ADD COLUMN IF NOT EXISTS message_date date;

UPDATE public.guestbook
SET message_date = (created_at AT TIME ZONE 'Asia/Shanghai')::date
WHERE message_date IS NULL;

ALTER TABLE public.guestbook
  ALTER COLUMN message_date SET DEFAULT ((now() AT TIME ZONE 'Asia/Shanghai')::date),
  ALTER COLUMN message_date SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS guestbook_visitor_day_uidx
  ON public.guestbook (visitor_id, message_date);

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

REVOKE ALL ON FUNCTION public.add_guestbook_message(uuid, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.add_guestbook_message(uuid, text, text, text) TO anon, authenticated;
