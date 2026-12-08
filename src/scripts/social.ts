export const CHALK_COLORS = [
  { id: 'pink', label: '粉色', hex: '#f29ab8' },
  { id: 'red', label: '红色', hex: '#ef857d' },
  { id: 'orange', label: '橙色', hex: '#f2ad62' },
  { id: 'yellow', label: '黄色', hex: '#f4d77d' },
  { id: 'white', label: '白色', hex: '#fff8e7' },
  { id: 'blue', label: '蓝色', hex: '#8dcee8' },
  { id: 'purple', label: '紫色', hex: '#b8a4dd' },
] as const;

export type ChalkColor = (typeof CHALK_COLORS)[number]['id'];

export interface GuestbookMessage {
  id: number;
  name: string;
  body: string;
  color: ChalkColor;
  created_at: string;
}

export interface LikeResult {
  total: number;
  used: number;
  remaining: number;
  allowed: boolean;
}

const supabaseUrl = (import.meta.env.PUBLIC_SUPABASE_URL || '').replace(/\/$/, '');
const supabaseKey = import.meta.env.PUBLIC_SUPABASE_ANON_KEY || '';
const VISITOR_KEY = 'shiliu:visitor-id';
const LIKE_DATE_KEY = 'shiliu:like-date';
const LIKE_USED_KEY = 'shiliu:like-used';

export const isSocialConfigured = Boolean(supabaseUrl && supabaseKey);

async function rpc<T>(name: string, args: Record<string, unknown> = {}): Promise<T> {
  if (!isSocialConfigured) {
    throw new Error('留言板还在准备中，请稍后再来。');
  }

  const response = await fetch(`${supabaseUrl}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: {
      apikey: supabaseKey,
      Authorization: `Bearer ${supabaseKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(args),
  });

  const data = await response.json().catch(() => null);
  if (!response.ok) {
    throw new Error(data?.message || '网络开小差了，请稍后再试。');
  }
  return data as T;
}

export function getVisitorId(): string {
  let id = localStorage.getItem(VISITOR_KEY);
  if (!id) {
    if (crypto.randomUUID) {
      id = crypto.randomUUID();
    } else {
      const bytes = crypto.getRandomValues(new Uint8Array(16));
      bytes[6] = (bytes[6] & 0x0f) | 0x40;
      bytes[8] = (bytes[8] & 0x3f) | 0x80;
      const hex = [...bytes].map((byte) => byte.toString(16).padStart(2, '0')).join('');
      id = `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
    }
    localStorage.setItem(VISITOR_KEY, id);
  }
  return id;
}

export function getShanghaiDate(date = new Date()): string {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(date);
  const get = (type: string) => parts.find((part) => part.type === type)?.value || '';
  return `${get('year')}-${get('month')}-${get('day')}`;
}

export function getLocalLikeCount(): number {
  const today = getShanghaiDate();
  if (localStorage.getItem(LIKE_DATE_KEY) !== today) {
    localStorage.setItem(LIKE_DATE_KEY, today);
    localStorage.setItem(LIKE_USED_KEY, '0');
    return 0;
  }
  return Math.min(10, Math.max(0, Number(localStorage.getItem(LIKE_USED_KEY)) || 0));
}

function saveLocalLikeCount(count: number) {
  localStorage.setItem(LIKE_DATE_KEY, getShanghaiDate());
  localStorage.setItem(LIKE_USED_KEY, String(Math.min(10, Math.max(0, count))));
}

export async function fetchLikes(): Promise<number> {
  return rpc<number>('get_site_likes');
}

export async function addLike(): Promise<LikeResult> {
  const result = await rpc<LikeResult>('add_site_like', { p_visitor_id: getVisitorId() });
  saveLocalLikeCount(result.used);
  return result;
}

export async function fetchMessages(): Promise<GuestbookMessage[]> {
  return rpc<GuestbookMessage[]>('get_guestbook', { p_limit: 80 });
}

export async function addMessage(name: string, body: string, color: ChalkColor): Promise<GuestbookMessage> {
  return rpc<GuestbookMessage>('add_guestbook_message', {
    p_visitor_id: getVisitorId(),
    p_name: name.trim() || null,
    p_body: body.trim(),
    p_color: color,
  });
}
