import { supabase } from '@/lib/supabase';

let hasWarnedMissingApiUrl = false;

function getApiBaseUrl(): string {
  const apiUrl = process.env.EXPO_PUBLIC_API_URL;

  if (!apiUrl) {
    if (!hasWarnedMissingApiUrl) {
      console.warn(
        '[apiClient] Missing EXPO_PUBLIC_API_URL. Copy .env.example to .env and point it at the Express API gateway in api/.'
      );
      hasWarnedMissingApiUrl = true;
    }

    throw new Error('API is not configured. Set EXPO_PUBLIC_API_URL in your .env file.');
  }

  return apiUrl.replace(/\/$/, '');
}

async function getAccessToken(): Promise<string> {
  const {
    data: { session },
  } = await supabase.auth.getSession();

  if (!session?.access_token) {
    throw new Error('No active session. Please sign in again.');
  }

  return session.access_token;
}

async function request<T>(method: 'GET' | 'PATCH' | 'POST', path: string, body?: unknown): Promise<T> {
  const [baseUrl, accessToken] = await Promise.all([Promise.resolve(getApiBaseUrl()), getAccessToken()]);
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    ...(body !== undefined ? { body: JSON.stringify(body) } : {}),
  });

  const text = await response.text();
  const payload = text ? (JSON.parse(text) as unknown) : null;

  if (!response.ok) {
    const message =
      payload && typeof payload === 'object' && 'error' in payload && typeof payload.error === 'string'
        ? payload.error
        : 'Request failed.';
    throw new Error(message);
  }

  return payload as T;
}

export const apiClient = {
  get<T>(path: string): Promise<T> {
    return request<T>('GET', path);
  },

  patch<T>(path: string, body: unknown): Promise<T> {
    return request<T>('PATCH', path, body);
  },

  post<T>(path: string, body?: unknown): Promise<T> {
    return request<T>('POST', path, body);
  },
};
