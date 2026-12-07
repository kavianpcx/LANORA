export function normalizeServerAddress(raw: string): string {
  const trimmed = raw.trim();
  const url = new URL(/^https?:\/\//i.test(trimmed) ? trimmed : `https://${trimmed}`);

  if (
    !url.hostname ||
    url.username ||
    url.password ||
    url.hash ||
    url.search ||
    (url.protocol !== 'https:' &&
      !(url.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(url.hostname)))
  ) {
    throw new Error('Use a valid HTTPS address and port. HTTP is only allowed on localhost.');
  }

  return url.origin + url.pathname.replace(/\/+$/, '');
}
