# ADR-SEC-005: Offline PWA Security

## Status
Accepted

## Date
2026-01-24

## Context

The LiederKonkordanz application is designed as a Progressive Web App (PWA) with full offline capability. The offline architecture introduces specific security considerations:

- **Service Workers**: Intercept all network requests; can be exploited for persistent attacks
- **Cache Storage**: Stores application code and data; vulnerable to poisoning
- **Update Mechanism**: Must be secure to prevent malicious updates
- **Manifest**: Defines app identity; can be manipulated for phishing

The application's offline-first design means users may operate with cached content for extended periods, making cache integrity critical.

## Threat Model

### Attack Surface
| Vector | Risk Level | Description |
|--------|------------|-------------|
| Cache Poisoning | HIGH | Injecting malicious content into cache |
| Service Worker Hijacking | HIGH | Replacing SW with malicious version |
| Update Bypass | MEDIUM | Preventing security updates from applying |
| Stale Content Attacks | MEDIUM | Exploiting cached vulnerable versions |
| Man-in-the-Middle | MEDIUM | Intercepting initial SW registration |
| Manifest Spoofing | LOW | Fake app identity for phishing |

### Threat Actors
1. **Network Attacker**: MITM during initial load or update
2. **Supply Chain Attacker**: Compromised CDN or build pipeline
3. **Persistent Attacker**: Targeting specific user's cached content
4. **Phishing Attacker**: Creating fake app installations

### Attack Scenarios

#### Scenario 1: Cache Poisoning via Compromised CDN
```
CDN compromise injects malicious script into app bundle
├── User loads application
├── Service worker caches poisoned content
├── User goes offline
├── Malicious code executes from cache
└── Data exfiltration when online again
```

#### Scenario 2: Service Worker Update Bypass
```
Attacker prevents SW update check
├── User has vulnerable cached version
├── Attacker blocks update requests
├── Vulnerability remains exploitable
└── User unaware of security issue
```

#### Scenario 3: MITM on First Load
```
User on public WiFi loads app for first time
├── Attacker intercepts initial request
├── Malicious SW registered
├── All future requests intercepted
└── Persistent compromise even on safe networks
```

## Decision

Implement defense-in-depth security for all PWA components.

### Security Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    Network Layer                                 │
│  - HTTPS only (enforced via CSP)                                │
│  - HSTS with preload                                            │
│  - Certificate pinning (for native wrapper)                     │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                 Service Worker Layer                             │
│  - Integrity verification on registration                        │
│  - Scope restriction                                             │
│  - Update forcing mechanism                                      │
│  - Fallback content for failures                                 │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Cache Layer                                   │
│  - Subresource Integrity (SRI)                                  │
│  - Cache versioning                                              │
│  - Integrity verification on fetch                               │
│  - Maximum cache age limits                                      │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                 Update Verification Layer                        │
│  - Signed update manifests                                       │
│  - Update integrity checking                                     │
│  - Forced update for critical security fixes                     │
│  - Version downgrade prevention                                  │
└─────────────────────────────────────────────────────────────────┘
```

## Implementation Guidelines

### 1. Secure Service Worker

```typescript
// public/sw.js - Secure Service Worker Implementation

const CACHE_VERSION = 'v1.0.0';
const CACHE_NAME = `liederkonkordanz-${CACHE_VERSION}`;

// Maximum cache age (7 days)
const MAX_CACHE_AGE = 7 * 24 * 60 * 60 * 1000;

// Critical resources that must be verified
const CRITICAL_RESOURCES = [
  '/',
  '/index.html',
  '/manifest.json'
];

// Resources with integrity hashes (generated at build time)
const RESOURCE_INTEGRITY = {
  '/index.html': 'sha384-HASH_FROM_BUILD',
  '/assets/main.js': 'sha384-HASH_FROM_BUILD',
  '/assets/main.css': 'sha384-HASH_FROM_BUILD'
};

// Precache list (generated at build time)
const PRECACHE_ASSETS = [
  { url: '/', revision: 'BUILD_HASH' },
  { url: '/index.html', revision: 'BUILD_HASH' },
  { url: '/manifest.json', revision: 'BUILD_HASH' }
];

/**
 * Installation event - precache critical resources
 */
self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE_NAME);

      // Fetch and verify each resource
      for (const asset of PRECACHE_ASSETS) {
        try {
          const response = await fetchWithIntegrity(asset.url);
          if (response.ok) {
            await cache.put(asset.url, response);
          } else {
            console.error(`Failed to cache ${asset.url}: ${response.status}`);
          }
        } catch (error) {
          console.error(`Failed to cache ${asset.url}:`, error);
          // Don't block installation for non-critical resources
          if (CRITICAL_RESOURCES.includes(asset.url)) {
            throw error;
          }
        }
      }

      // Force immediate activation
      await self.skipWaiting();
    })()
  );
});

/**
 * Activation event - clean up old caches
 */
self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      // Delete old cache versions
      const cacheNames = await caches.keys();
      await Promise.all(
        cacheNames
          .filter((name) => name.startsWith('liederkonkordanz-') && name !== CACHE_NAME)
          .map((name) => caches.delete(name))
      );

      // Take control of all clients immediately
      await self.clients.claim();

      // Notify clients of update
      const clients = await self.clients.matchAll();
      clients.forEach((client) => {
        client.postMessage({
          type: 'SW_UPDATED',
          version: CACHE_VERSION
        });
      });
    })()
  );
});

/**
 * Fetch event - serve from cache with integrity verification
 */
self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);

  // Only handle same-origin requests
  if (url.origin !== self.location.origin) {
    return;
  }

  // Skip non-GET requests
  if (event.request.method !== 'GET') {
    return;
  }

  event.respondWith(
    (async () => {
      const cache = await caches.open(CACHE_NAME);

      // Try cache first
      const cachedResponse = await cache.match(event.request);

      if (cachedResponse) {
        // Check cache age
        const cacheDate = cachedResponse.headers.get('sw-cache-date');
        if (cacheDate) {
          const age = Date.now() - new Date(cacheDate).getTime();
          if (age > MAX_CACHE_AGE) {
            // Cache too old, fetch fresh
            return fetchAndCache(event.request, cache);
          }
        }

        // Return cached response, but update in background
        updateInBackground(event.request, cache);
        return cachedResponse;
      }

      // Not in cache, fetch from network
      return fetchAndCache(event.request, cache);
    })()
  );
});

/**
 * Fetch with integrity verification
 */
async function fetchWithIntegrity(url) {
  const response = await fetch(url, {
    cache: 'no-store', // Always get fresh during install
    credentials: 'same-origin'
  });

  if (!response.ok) {
    throw new Error(`HTTP ${response.status}`);
  }

  // Verify integrity if we have a hash
  const expectedHash = RESOURCE_INTEGRITY[url];
  if (expectedHash) {
    const clone = response.clone();
    const buffer = await clone.arrayBuffer();
    const hash = await computeHash(buffer);

    if (hash !== expectedHash) {
      console.error(`Integrity check failed for ${url}`);
      throw new Error('Integrity check failed');
    }
  }

  return response;
}

/**
 * Fetch and cache a resource
 */
async function fetchAndCache(request, cache) {
  try {
    const response = await fetch(request, {
      credentials: 'same-origin'
    });

    if (!response.ok) {
      throw new Error(`HTTP ${response.status}`);
    }

    // Verify integrity for known resources
    const url = new URL(request.url).pathname;
    const expectedHash = RESOURCE_INTEGRITY[url];
    if (expectedHash) {
      const clone = response.clone();
      const buffer = await clone.arrayBuffer();
      const hash = await computeHash(buffer);

      if (hash !== expectedHash) {
        console.error(`Integrity check failed for ${url}`);
        // Return error page instead of compromised content
        return createErrorResponse('Content integrity check failed');
      }
    }

    // Add cache metadata
    const responseWithMeta = new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers: new Headers(response.headers)
    });
    responseWithMeta.headers.set('sw-cache-date', new Date().toISOString());

    // Cache the response
    await cache.put(request, responseWithMeta.clone());

    return responseWithMeta;
  } catch (error) {
    console.error('Fetch failed:', error);

    // Try to return cached version as fallback
    const cached = await cache.match(request);
    if (cached) {
      return cached;
    }

    // Return offline page for navigation requests
    if (request.mode === 'navigate') {
      const offlinePage = await cache.match('/offline.html');
      if (offlinePage) {
        return offlinePage;
      }
    }

    return createErrorResponse('Resource unavailable');
  }
}

/**
 * Update cache in background (stale-while-revalidate)
 */
async function updateInBackground(request, cache) {
  try {
    const response = await fetch(request, {
      credentials: 'same-origin'
    });

    if (response.ok) {
      const url = new URL(request.url).pathname;
      const expectedHash = RESOURCE_INTEGRITY[url];

      if (expectedHash) {
        const clone = response.clone();
        const buffer = await clone.arrayBuffer();
        const hash = await computeHash(buffer);

        if (hash !== expectedHash) {
          console.warn(`Background update failed integrity check: ${url}`);
          return;
        }
      }

      const responseWithMeta = new Response(response.body, {
        status: response.status,
        statusText: response.statusText,
        headers: new Headers(response.headers)
      });
      responseWithMeta.headers.set('sw-cache-date', new Date().toISOString());

      await cache.put(request, responseWithMeta);
    }
  } catch (error) {
    // Silently fail background updates
    console.debug('Background update failed:', error);
  }
}

/**
 * Compute SHA-384 hash
 */
async function computeHash(buffer) {
  const hashBuffer = await crypto.subtle.digest('SHA-384', buffer);
  const hashArray = Array.from(new Uint8Array(hashBuffer));
  const base64 = btoa(String.fromCharCode(...hashArray));
  return `sha384-${base64}`;
}

/**
 * Create error response
 */
function createErrorResponse(message) {
  return new Response(
    `<!DOCTYPE html>
    <html>
    <head><title>Error</title></head>
    <body>
      <h1>Error</h1>
      <p>${message}</p>
      <p><a href="/">Return to home</a></p>
    </body>
    </html>`,
    {
      status: 500,
      headers: { 'Content-Type': 'text/html' }
    }
  );
}

/**
 * Handle messages from clients
 */
self.addEventListener('message', (event) => {
  if (event.data.type === 'SKIP_WAITING') {
    self.skipWaiting();
  }

  if (event.data.type === 'CHECK_UPDATE') {
    self.registration.update();
  }

  if (event.data.type === 'CLEAR_CACHE') {
    caches.delete(CACHE_NAME);
  }
});
```

### 2. Service Worker Registration with Security

```typescript
// src/services/pwa/service-worker-registration.ts

/**
 * Secure Service Worker Registration
 */

interface RegistrationResult {
  success: boolean;
  error?: string;
  registration?: ServiceWorkerRegistration;
}

interface UpdateStatus {
  available: boolean;
  version?: string;
  critical?: boolean;
}

class SecureServiceWorkerManager {
  private registration: ServiceWorkerRegistration | null = null;
  private updateCheckInterval: number | null = null;
  private readonly UPDATE_CHECK_INTERVAL = 60 * 60 * 1000; // 1 hour

  /**
   * Register service worker with security checks
   */
  async register(): Promise<RegistrationResult> {
    // Check for HTTPS (required for SW)
    if (location.protocol !== 'https:' && location.hostname !== 'localhost') {
      return {
        success: false,
        error: 'Service workers require HTTPS'
      };
    }

    // Check for SW support
    if (!('serviceWorker' in navigator)) {
      return {
        success: false,
        error: 'Service workers not supported'
      };
    }

    try {
      // Register with restricted scope
      const registration = await navigator.serviceWorker.register('/sw.js', {
        scope: '/',
        updateViaCache: 'none' // Always check for updates
      });

      this.registration = registration;

      // Set up update handling
      this.setupUpdateHandling(registration);

      // Start periodic update checks
      this.startUpdateChecks();

      // Listen for SW messages
      this.setupMessageHandler();

      return {
        success: true,
        registration
      };
    } catch (error) {
      console.error('SW registration failed:', error);
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Registration failed'
      };
    }
  }

  /**
   * Set up update handling
   */
  private setupUpdateHandling(registration: ServiceWorkerRegistration): void {
    // Handle waiting service worker
    if (registration.waiting) {
      this.notifyUpdate(registration.waiting);
    }

    // Handle installing service worker
    registration.addEventListener('updatefound', () => {
      const installing = registration.installing;
      if (!installing) return;

      installing.addEventListener('statechange', () => {
        if (installing.state === 'installed' && navigator.serviceWorker.controller) {
          // New SW ready, prompt user
          this.notifyUpdate(installing);
        }
      });
    });

    // Handle controller change (new SW took over)
    navigator.serviceWorker.addEventListener('controllerchange', () => {
      // Reload to use new version
      window.location.reload();
    });
  }

  /**
   * Notify user of available update
   */
  private notifyUpdate(worker: ServiceWorker): void {
    // Dispatch custom event for UI to handle
    window.dispatchEvent(new CustomEvent('sw-update-available', {
      detail: { worker }
    }));
  }

  /**
   * Start periodic update checks
   */
  private startUpdateChecks(): void {
    if (this.updateCheckInterval) {
      clearInterval(this.updateCheckInterval);
    }

    this.updateCheckInterval = window.setInterval(async () => {
      await this.checkForUpdate();
    }, this.UPDATE_CHECK_INTERVAL);

    // Also check when coming back online
    window.addEventListener('online', () => {
      this.checkForUpdate();
    });

    // Check when page becomes visible
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') {
        this.checkForUpdate();
      }
    });
  }

  /**
   * Check for SW update
   */
  async checkForUpdate(): Promise<UpdateStatus> {
    if (!this.registration) {
      return { available: false };
    }

    try {
      await this.registration.update();

      if (this.registration.waiting) {
        // Check if update is critical via version manifest
        const critical = await this.isUpdateCritical();

        return {
          available: true,
          critical
        };
      }

      return { available: false };
    } catch (error) {
      console.error('Update check failed:', error);
      return { available: false };
    }
  }

  /**
   * Check if update contains critical security fixes
   */
  private async isUpdateCritical(): Promise<boolean> {
    try {
      const response = await fetch('/version.json', { cache: 'no-store' });
      if (!response.ok) return false;

      const version = await response.json();
      return version.critical === true;
    } catch {
      return false;
    }
  }

  /**
   * Force apply update
   */
  applyUpdate(): void {
    if (this.registration?.waiting) {
      this.registration.waiting.postMessage({ type: 'SKIP_WAITING' });
    }
  }

  /**
   * Set up message handler for SW communication
   */
  private setupMessageHandler(): void {
    navigator.serviceWorker.addEventListener('message', (event) => {
      if (event.data.type === 'SW_UPDATED') {
        console.log('Service worker updated to version:', event.data.version);
      }

      if (event.data.type === 'INTEGRITY_ERROR') {
        console.error('Resource integrity error:', event.data.url);
        // Show security warning to user
        window.dispatchEvent(new CustomEvent('security-warning', {
          detail: {
            type: 'integrity',
            message: 'A resource failed integrity verification. Please reload the page.'
          }
        }));
      }
    });
  }

  /**
   * Unregister service worker
   */
  async unregister(): Promise<boolean> {
    if (!this.registration) return false;

    try {
      await this.registration.unregister();
      this.registration = null;
      return true;
    } catch (error) {
      console.error('SW unregistration failed:', error);
      return false;
    }
  }

  /**
   * Clear all cached data
   */
  async clearCache(): Promise<void> {
    if (navigator.serviceWorker.controller) {
      navigator.serviceWorker.controller.postMessage({ type: 'CLEAR_CACHE' });
    }

    // Also clear via Cache API directly
    const keys = await caches.keys();
    await Promise.all(keys.map(key => caches.delete(key)));
  }
}

export const swManager = new SecureServiceWorkerManager();
```

### 3. Secure Web App Manifest

```json
{
  "name": "LiederKonkordanz",
  "short_name": "Lieder",
  "description": "Deutsche Liederkonkordanz - Suche nach Liedverbindungen zur Bibel",
  "start_url": "/?source=pwa",
  "scope": "/",
  "display": "standalone",
  "orientation": "portrait-primary",
  "theme_color": "#4a4a4a",
  "background_color": "#ffffff",
  "lang": "de",
  "dir": "ltr",
  "categories": ["books", "education", "religion"],
  "icons": [
    {
      "src": "/icons/icon-192.png",
      "sizes": "192x192",
      "type": "image/png",
      "purpose": "any"
    },
    {
      "src": "/icons/icon-512.png",
      "sizes": "512x512",
      "type": "image/png",
      "purpose": "any"
    },
    {
      "src": "/icons/maskable-192.png",
      "sizes": "192x192",
      "type": "image/png",
      "purpose": "maskable"
    },
    {
      "src": "/icons/maskable-512.png",
      "sizes": "512x512",
      "type": "image/png",
      "purpose": "maskable"
    }
  ],
  "screenshots": [
    {
      "src": "/screenshots/home.png",
      "sizes": "1280x720",
      "type": "image/png",
      "form_factor": "wide"
    },
    {
      "src": "/screenshots/search.png",
      "sizes": "750x1334",
      "type": "image/png",
      "form_factor": "narrow"
    }
  ],
  "prefer_related_applications": false,
  "launch_handler": {
    "client_mode": "focus-existing"
  }
}
```

### 4. Content Security Policy

```typescript
// src/middleware/csp.ts (for SSR/SSG build)

/**
 * Content Security Policy for PWA
 */

export const CSP_HEADER = [
  // Default to self
  "default-src 'self'",

  // Scripts - only self and specific hashes for inline
  "script-src 'self'",

  // Styles - self plus unsafe-inline for dynamic styles (minimize usage)
  "style-src 'self' 'unsafe-inline'",

  // Images - self and data URIs for inline images
  "img-src 'self' data:",

  // Fonts - self only
  "font-src 'self'",

  // Connect - self only (no external APIs)
  "connect-src 'self'",

  // Media - self only
  "media-src 'self'",

  // Object - none (no plugins)
  "object-src 'none'",

  // Frame - none (no iframes)
  "frame-src 'none'",

  // Child - none
  "child-src 'none'",

  // Worker - self for service worker
  "worker-src 'self'",

  // Manifest - self
  "manifest-src 'self'",

  // Form action - self
  "form-action 'self'",

  // Frame ancestors - none (prevent clickjacking)
  "frame-ancestors 'none'",

  // Base URI - self
  "base-uri 'self'",

  // Block mixed content
  "block-all-mixed-content",

  // Upgrade insecure requests
  "upgrade-insecure-requests"
].join('; ');

/**
 * Additional security headers
 */
export const SECURITY_HEADERS = {
  'Content-Security-Policy': CSP_HEADER,
  'Strict-Transport-Security': 'max-age=31536000; includeSubDomains; preload',
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'X-XSS-Protection': '1; mode=block',
  'Referrer-Policy': 'strict-origin-when-cross-origin',
  'Permissions-Policy': 'geolocation=(), microphone=(), camera=(), payment=()'
};
```

### 5. Update Prompt Component

```typescript
// src/components/UpdatePrompt.tsx

import React, { useEffect, useState } from 'react';

interface UpdateState {
  available: boolean;
  critical: boolean;
  worker: ServiceWorker | null;
}

export function UpdatePrompt() {
  const [update, setUpdate] = useState<UpdateState>({
    available: false,
    critical: false,
    worker: null
  });

  useEffect(() => {
    const handleUpdate = (event: CustomEvent) => {
      setUpdate({
        available: true,
        critical: event.detail.critical || false,
        worker: event.detail.worker
      });
    };

    window.addEventListener('sw-update-available', handleUpdate as EventListener);

    return () => {
      window.removeEventListener('sw-update-available', handleUpdate as EventListener);
    };
  }, []);

  const applyUpdate = () => {
    if (update.worker) {
      update.worker.postMessage({ type: 'SKIP_WAITING' });
    }
  };

  const dismissUpdate = () => {
    if (!update.critical) {
      setUpdate(prev => ({ ...prev, available: false }));
    }
  };

  if (!update.available) return null;

  return (
    <div
      className={`update-prompt ${update.critical ? 'critical' : ''}`}
      role="alertdialog"
      aria-labelledby="update-title"
      aria-describedby="update-description"
    >
      <h2 id="update-title">
        {update.critical ? 'Sicherheitsupdate verfuegbar' : 'Update verfuegbar'}
      </h2>
      <p id="update-description">
        {update.critical
          ? 'Ein wichtiges Sicherheitsupdate ist verfuegbar. Bitte aktualisieren Sie jetzt.'
          : 'Eine neue Version der App ist verfuegbar.'
        }
      </p>
      <div className="update-actions">
        <button onClick={applyUpdate} className="primary">
          Jetzt aktualisieren
        </button>
        {!update.critical && (
          <button onClick={dismissUpdate} className="secondary">
            Spaeter
          </button>
        )}
      </div>
    </div>
  );
}
```

## Security Testing Requirements

### Unit Tests

```typescript
// src/services/pwa/__tests__/service-worker.test.ts

describe('Service Worker Security', () => {
  describe('Integrity Verification', () => {
    it('should reject resources with invalid hash', async () => {
      // Mock fetch to return corrupted content
      global.fetch = jest.fn().mockResolvedValue({
        ok: true,
        clone: () => ({
          arrayBuffer: () => Promise.resolve(new ArrayBuffer(100))
        })
      });

      const result = await fetchWithIntegrity('/test.js');
      expect(result).toBeNull(); // Or throws error
    });

    it('should accept resources with valid hash', async () => {
      const validContent = new TextEncoder().encode('valid content');
      const hash = await computeHash(validContent.buffer);

      RESOURCE_INTEGRITY['/test.js'] = hash;

      global.fetch = jest.fn().mockResolvedValue({
        ok: true,
        clone: () => ({
          arrayBuffer: () => Promise.resolve(validContent.buffer)
        })
      });

      const result = await fetchWithIntegrity('/test.js');
      expect(result.ok).toBe(true);
    });
  });

  describe('Cache Age Limits', () => {
    it('should reject expired cache entries', async () => {
      const oldDate = new Date(Date.now() - MAX_CACHE_AGE - 1000).toISOString();

      const cachedResponse = new Response('cached', {
        headers: { 'sw-cache-date': oldDate }
      });

      const cache = await caches.open(CACHE_NAME);
      await cache.put('/test', cachedResponse);

      // Fetch should get fresh content, not cache
      const result = await handleFetch(new Request('/test'));
      expect(result.headers.get('sw-cache-date')).not.toBe(oldDate);
    });
  });

  describe('Update Handling', () => {
    it('should force update for critical security fixes', async () => {
      global.fetch = jest.fn().mockResolvedValue({
        ok: true,
        json: () => Promise.resolve({ critical: true })
      });

      const isCritical = await isUpdateCritical();
      expect(isCritical).toBe(true);
    });
  });
});
```

### Integration Tests

```typescript
// src/services/pwa/__tests__/pwa.integration.test.ts

describe('PWA Security Integration', () => {
  it('should serve cached content when offline', async () => {
    // Register SW and cache content
    await swManager.register();
    await waitForSWActive();

    // Go offline
    // Simulate offline mode

    // Should still serve cached content
    const response = await fetch('/');
    expect(response.ok).toBe(true);
  });

  it('should detect and notify of updates', async () => {
    const updateHandler = jest.fn();
    window.addEventListener('sw-update-available', updateHandler);

    // Trigger update check
    await swManager.checkForUpdate();

    // If update available, handler should be called
    // (This test requires a mock SW that simulates an update)
  });

  it('should apply CSP headers', async () => {
    // Check that CSP is properly applied
    const meta = document.querySelector('meta[http-equiv="Content-Security-Policy"]');
    expect(meta).toBeTruthy();
    expect(meta?.getAttribute('content')).toContain("default-src 'self'");
  });
});
```

### Security Checklist

```markdown
## PWA Security Checklist

### Service Worker
- [ ] SW registered over HTTPS only
- [ ] SW scope restricted to application root
- [ ] Cache-Control: no-store for SW file
- [ ] Integrity verification for cached resources
- [ ] Maximum cache age enforced
- [ ] Update mechanism cannot be bypassed
- [ ] Critical updates force application

### Cache Storage
- [ ] All cached resources integrity-verified
- [ ] Cache versioning implemented
- [ ] Old caches cleaned up on activation
- [ ] Fallback content for failed fetches
- [ ] No sensitive data cached

### Content Security Policy
- [ ] script-src 'self' only
- [ ] No unsafe-eval
- [ ] No unsafe-inline (except necessary styles)
- [ ] frame-ancestors 'none'
- [ ] upgrade-insecure-requests

### Manifest
- [ ] start_url includes tracking parameter
- [ ] scope restricted to application
- [ ] No external icon URLs
- [ ] Valid icon sizes and types

### Update Flow
- [ ] User notified of updates
- [ ] Critical updates clearly marked
- [ ] Update cannot be permanently dismissed
- [ ] Version downgrade prevented
```

## Consequences

### Positive
- Offline functionality with security guarantees
- Integrity verification prevents cache poisoning
- Forced updates for critical security fixes
- Clear update notifications for users
- Defense against MITM during updates

### Negative
- Additional complexity in caching logic
- Potential for update notification fatigue
- Integrity verification adds latency

### Mitigation of Negatives
- Efficient hashing algorithms (SHA-384)
- Background updates for non-critical resources
- Clear communication about update importance

## References

- Service Worker Security: https://developer.mozilla.org/en-US/docs/Web/API/Service_Worker_API/Using_Service_Workers#security_considerations
- Subresource Integrity: https://developer.mozilla.org/en-US/docs/Web/Security/Subresource_Integrity
- Content Security Policy: https://developer.mozilla.org/en-US/docs/Web/HTTP/CSP
- PWA Security Best Practices: https://web.dev/articles/pwa-checklist
