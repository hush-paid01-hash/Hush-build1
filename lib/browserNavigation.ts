// The wildcard WebView origin whitelist routes custom schemes through this policy
// instead of allowing React Native WebView's default Linking.openURL fallback.
export const HUSH_ORIGIN_WHITELIST = ['*'];

export function safeWebUrl(value: unknown): string | null {
  if (typeof value !== 'string' || value.length > 8192 || /[\s\\\u0000-\u001f]/.test(value)) return null;
  if (!/^https?:\/\//i.test(value)) return null;
  try {
    const url = new URL(value);
    if (!url.hostname || url.username || url.password || !['https:', 'http:'].includes(url.protocol)) return null;
    return url.href;
  } catch { return null; }
}

export function allowsInHush(value: unknown): boolean {
  // These are internal inert WebView documents, not operating-system app links.
  if (value === 'about:blank' || value === 'about:srcdoc') return true;
  return safeWebUrl(value) !== null;
}

export function resolveBrowserInput(input: string): string | null {
  const value = input.trim();
  if (!value) return null;
  if (/^https?:\/\//i.test(value)) return safeWebUrl(value);
  if (value.startsWith('//') || /^[a-z][a-z0-9+.-]*:/i.test(value)) return null;
  if (!/\s/.test(value) && value.includes('.')) return safeWebUrl('https://' + value);
  return 'https://www.google.com/search?q=' + encodeURIComponent(value);
}
