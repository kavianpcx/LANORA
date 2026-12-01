import { describe, expect, it } from 'vitest';
import { normalizeServerAddress } from './serverAddress';

describe('normalizeServerAddress', () => {
  it('adds HTTPS to a bare host and trims whitespace', () => {
    expect(normalizeServerAddress('  games.example.com  ')).toBe('https://games.example.com');
  });

  it('preserves an explicit HTTPS port and path while removing trailing slashes', () => {
    expect(normalizeServerAddress('https://games.example.com:8443/lanora/'))
      .toBe('https://games.example.com:8443/lanora');
  });

  it('allows HTTP only on localhost addresses', () => {
    expect(normalizeServerAddress('http://localhost:1420/')).toBe('http://localhost:1420');
    expect(normalizeServerAddress('http://127.0.0.1:8080')).toBe('http://127.0.0.1:8080');
  });

  it.each([
    'http://games.example.com',
    'https://user:secret@games.example.com',
    'https://games.example.com?token=secret',
    'https://games.example.com/#room',
    'https://games.example.com:99999',
  ])('rejects an unsafe or invalid address: %s', address => {
    expect(() => normalizeServerAddress(address)).toThrow();
  });
});
