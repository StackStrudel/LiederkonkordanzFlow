# ADR-009: Security Architecture

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application operates as an offline-first PWA handling sensitive religious texts and user data. While it primarily runs locally, security considerations are still critical:

### Assets to Protect

1. **Hymn Texts**: Copyrighted content from various hymnbooks
2. **Bible Text**: Public domain (Luther 1912) but with integrity requirements
3. **User Preferences**: Personal settings and history
4. **Search History**: May reveal user's spiritual interests
5. **Vector Embeddings**: Derived data representing text semantics
6. **Export Files**: Generated concordance lists

### Threat Model

| Threat | Likelihood | Impact | Mitigation Priority |
|--------|------------|--------|---------------------|
| XSS attacks via search input | Medium | High | Critical |
| Data exfiltration via exports | Low | Medium | High |
| Service worker cache poisoning | Low | High | High |
| IndexedDB data corruption | Medium | Medium | Medium |
| Third-party dependency vulnerabilities | High | Medium | High |
| Local storage data theft | Low | Low | Low |

### Compliance Requirements

1. **GDPR**: User data (search history, preferences) must be controllable
2. **Copyright**: Hymnbook content licensing must be respected
3. **Accessibility**: WCAG 2.1 AA (security features must be accessible)

### Offline-First Security Challenges

1. No server to validate inputs
2. All processing happens in untrusted environment
3. Cannot rely on server-side sanitization
4. Must trust browser security model

## Decision

**We will implement a defense-in-depth security architecture with client-side input validation, Content Security Policy, Subresource Integrity, and secure coding practices, following the principle of least privilege.**

### Security Architecture Overview

```
+-----------------------------------------------------------------------+
|                         Security Layers                                |
+-----------------------------------------------------------------------+
|                                                                       |
|  Layer 1: Content Security Policy (CSP)                               |
|  ┌─────────────────────────────────────────────────────────────────┐  |
|  │ - Restrict script sources                                        │  |
|  │ - Block inline scripts (except nonce-based)                      │  |
|  │ - Prevent clickjacking                                           │  |
|  │ - Disable dangerous features                                     │  |
|  └─────────────────────────────────────────────────────────────────┘  |
|                                                                       |
|  Layer 2: Input Validation & Sanitization                             |
|  ┌─────────────────────────────────────────────────────────────────┐  |
|  │ - Zod schema validation                                          │  |
|  │ - DOMPurify for any HTML rendering                               │  |
|  │ - Strict type checking                                           │  |
|  │ - German character whitelist                                     │  |
|  └─────────────────────────────────────────────────────────────────┘  |
|                                                                       |
|  Layer 3: Secure Storage                                              |
|  ┌─────────────────────────────────────────────────────────────────┐  |
|  │ - IndexedDB with structured data                                 │  |
|  │ - No eval() of stored data                                       │  |
|  │ - Version-controlled schema                                      │  |
|  │ - Integrity checksums for critical data                          │  |
|  └─────────────────────────────────────────────────────────────────┘  |
|                                                                       |
|  Layer 4: Service Worker Security                                     |
|  ┌─────────────────────────────────────────────────────────────────┐  |
|  │ - Subresource Integrity (SRI) for cached assets                  │  |
|  │ - Strict cache validation                                        │  |
|  │ - HTTPS-only fetch                                               │  |
|  │ - Cache versioning                                               │  |
|  └─────────────────────────────────────────────────────────────────┘  |
|                                                                       |
|  Layer 5: Dependency Security                                         |
|  ┌─────────────────────────────────────────────────────────────────┐  |
|  │ - Regular npm audit                                              │  |
|  │ - Lock file integrity                                            │  |
|  │ - Minimal dependencies                                           │  |
|  │ - SRI for CDN resources                                          │  |
|  └─────────────────────────────────────────────────────────────────┘  |
|                                                                       |
+-----------------------------------------------------------------------+
```

### Component Security Specifications

#### 1. Content Security Policy

```typescript
// src/hooks.server.ts (SvelteKit)
import type { Handle } from '@sveltejs/kit';

export const handle: Handle = async ({ event, resolve }) => {
  const response = await resolve(event);

  // Generate nonce for inline scripts
  const nonce = crypto.randomUUID();

  response.headers.set('Content-Security-Policy', [
    "default-src 'self'",
    `script-src 'self' 'nonce-${nonce}'`,
    "style-src 'self' 'unsafe-inline'",  // Svelte requires this
    "img-src 'self' data: blob:",
    "font-src 'self'",
    "connect-src 'self'",
    "worker-src 'self' blob:",
    "frame-ancestors 'none'",
    "form-action 'self'",
    "base-uri 'self'",
    "object-src 'none'"
  ].join('; '));

  response.headers.set('X-Content-Type-Options', 'nosniff');
  response.headers.set('X-Frame-Options', 'DENY');
  response.headers.set('Referrer-Policy', 'strict-origin-when-cross-origin');
  response.headers.set('Permissions-Policy',
    'geolocation=(), microphone=(), camera=()');

  return response;
};
```

#### 2. Input Validation with Zod

```typescript
// src/lib/validation/schemas.ts
import { z } from 'zod';

// German text pattern: allows letters, umlauts, numbers, basic punctuation
const germanTextPattern = /^[\p{L}\p{N}\s.,;:!?'"()-]+$/u;

// Bible reference pattern
const bibleRefPattern = /^(\d\.)?[A-Za-zäöüÄÖÜß]+\.?\s*\d+[,:.]\d+(-\d+)?$/;

export const SearchQuerySchema = z.object({
  query: z.string()
    .min(1, 'Suchanfrage darf nicht leer sein')
    .max(500, 'Suchanfrage zu lang')
    .regex(germanTextPattern, 'Ungueltige Zeichen in der Suchanfrage')
    .transform(s => s.trim()),

  filters: z.object({
    hymnbooks: z.array(z.enum(['WGB', 'LS', 'EGB', 'GL', 'MB'])).optional(),
    minRelevance: z.number().min(0).max(1).optional(),
    limit: z.number().int().min(1).max(1000).default(50)
  }).optional()
});

export const BibleReferenceSchema = z.string()
  .regex(bibleRefPattern, 'Ungueltige Bibelstelle')
  .transform(ref => {
    // Normalize the reference
    return ref
      .replace(/\s+/g, '')
      .replace(/:/g, ',');
  });

export const ExportRequestSchema = z.object({
  listType: z.enum(['bible-to-hymns', 'keywords-to-hymns', 'full-concordance']),
  format: z.enum(['csv', 'xlsx', 'html', 'pdf', 'txt', 'md']),
  scope: z.object({
    bibleBooks: z.array(z.string()).optional(),
    keywords: z.array(z.string()).optional(),
    hymnbooks: z.array(z.string()).optional()
  }),
  options: z.record(z.unknown()).optional()
});

// Validation function with error handling
export function validateSearchQuery(input: unknown): z.infer<typeof SearchQuerySchema> {
  try {
    return SearchQuerySchema.parse(input);
  } catch (error) {
    if (error instanceof z.ZodError) {
      throw new ValidationError(
        'Invalid search query',
        error.errors.map(e => e.message)
      );
    }
    throw error;
  }
}
```

#### 3. HTML Sanitization

```typescript
// src/lib/security/sanitize.ts
import DOMPurify from 'dompurify';

// Configure DOMPurify for hymn text display
const purifyConfig: DOMPurify.Config = {
  ALLOWED_TAGS: ['p', 'br', 'strong', 'em', 'span'],
  ALLOWED_ATTR: ['class'],
  KEEP_CONTENT: true,
  USE_PROFILES: { html: true }
};

export function sanitizeHymnText(html: string): string {
  return DOMPurify.sanitize(html, purifyConfig);
}

// Strict text-only sanitization for search display
export function sanitizeSearchResult(text: string): string {
  return DOMPurify.sanitize(text, { ALLOWED_TAGS: [] });
}

// For export content - very restrictive
export function sanitizeExportContent(text: string): string {
  return text
    .replace(/[<>]/g, '')  // Remove angle brackets
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#x27;');
}
```

#### 4. Secure Storage Manager

```typescript
// src/lib/storage/secureStorage.ts
import { z } from 'zod';

interface StorageIntegrity {
  checksum: string;
  version: number;
  timestamp: number;
}

class SecureStorageManager {
  private db: IDBDatabase | null = null;

  async initialize(): Promise<void> {
    this.db = await this.openDatabase();
    await this.verifyIntegrity();
  }

  // Compute checksum for data integrity
  private async computeChecksum(data: ArrayBuffer): Promise<string> {
    const hashBuffer = await crypto.subtle.digest('SHA-256', data);
    const hashArray = Array.from(new Uint8Array(hashBuffer));
    return hashArray.map(b => b.toString(16).padStart(2, '0')).join('');
  }

  // Store data with integrity metadata
  async storeWithIntegrity<T>(
    storeName: string,
    key: string,
    data: T,
    schema: z.ZodType<T>
  ): Promise<void> {
    // Validate data before storing
    const validated = schema.parse(data);

    const serialized = JSON.stringify(validated);
    const encoder = new TextEncoder();
    const buffer = encoder.encode(serialized);

    const checksum = await this.computeChecksum(buffer);

    const record = {
      key,
      data: validated,
      integrity: {
        checksum,
        version: 1,
        timestamp: Date.now()
      } as StorageIntegrity
    };

    await this.put(storeName, record);
  }

  // Retrieve and verify data integrity
  async retrieveWithIntegrity<T>(
    storeName: string,
    key: string,
    schema: z.ZodType<T>
  ): Promise<T | null> {
    const record = await this.get(storeName, key);

    if (!record) return null;

    // Verify checksum
    const serialized = JSON.stringify(record.data);
    const encoder = new TextEncoder();
    const buffer = encoder.encode(serialized);
    const currentChecksum = await this.computeChecksum(buffer);

    if (currentChecksum !== record.integrity.checksum) {
      console.error('Data integrity violation detected', { key, storeName });
      throw new IntegrityError(`Data corruption detected for ${key}`);
    }

    // Validate against schema
    return schema.parse(record.data);
  }

  private async put(storeName: string, record: unknown): Promise<void> {
    return new Promise((resolve, reject) => {
      const tx = this.db!.transaction(storeName, 'readwrite');
      const store = tx.objectStore(storeName);
      const request = store.put(record);
      request.onsuccess = () => resolve();
      request.onerror = () => reject(request.error);
    });
  }

  private async get(storeName: string, key: string): Promise<any> {
    return new Promise((resolve, reject) => {
      const tx = this.db!.transaction(storeName, 'readonly');
      const store = tx.objectStore(storeName);
      const request = store.get(key);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }

  private async verifyIntegrity(): Promise<void> {
    // Verify critical data on startup
    const criticalStores = ['vectorIndex', 'metadata'];

    for (const store of criticalStores) {
      try {
        const records = await this.getAllFromStore(store);
        for (const record of records) {
          if (record.integrity) {
            const serialized = JSON.stringify(record.data);
            const encoder = new TextEncoder();
            const buffer = encoder.encode(serialized);
            const checksum = await this.computeChecksum(buffer);

            if (checksum !== record.integrity.checksum) {
              console.warn(`Integrity check failed for ${store}/${record.key}`);
              // Could trigger re-download or alert user
            }
          }
        }
      } catch (error) {
        console.error(`Failed to verify integrity of ${store}`, error);
      }
    }
  }

  private async getAllFromStore(storeName: string): Promise<any[]> {
    return new Promise((resolve, reject) => {
      const tx = this.db!.transaction(storeName, 'readonly');
      const store = tx.objectStore(storeName);
      const request = store.getAll();
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }

  private openDatabase(): Promise<IDBDatabase> {
    return new Promise((resolve, reject) => {
      const request = indexedDB.open('liederkonkordanz', 1);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }
}

export const secureStorage = new SecureStorageManager();
```

#### 5. Service Worker Security

```typescript
// src/service-worker.ts
import { build, files, version } from '$service-worker';

const CACHE_NAME = `liederkonkordanz-${version}`;

// Define integrity hashes for critical assets
const ASSET_INTEGRITY: Record<string, string> = {
  '/app.js': 'sha384-...',
  '/style.css': 'sha384-...'
};

// Assets that must be cached for offline
const CRITICAL_ASSETS = [
  ...build,
  ...files.filter(f => !f.includes('/assets/'))
];

self.addEventListener('install', (event: ExtendableEvent) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then(async (cache) => {
      // Cache with integrity validation where possible
      for (const asset of CRITICAL_ASSETS) {
        try {
          const response = await fetch(asset);

          // Verify integrity if hash is known
          if (ASSET_INTEGRITY[asset]) {
            const buffer = await response.clone().arrayBuffer();
            const hash = await computeHash(buffer);

            if (hash !== ASSET_INTEGRITY[asset]) {
              console.error(`Integrity check failed for ${asset}`);
              continue;  // Don't cache compromised assets
            }
          }

          await cache.put(asset, response);
        } catch (error) {
          console.warn(`Failed to cache ${asset}`, error);
        }
      }
    })
  );
});

self.addEventListener('fetch', (event: FetchEvent) => {
  const url = new URL(event.request.url);

  // Only handle same-origin requests
  if (url.origin !== self.location.origin) {
    return;
  }

  // Don't cache POST requests
  if (event.request.method !== 'GET') {
    return;
  }

  event.respondWith(
    caches.match(event.request).then((cached) => {
      if (cached) {
        return cached;
      }

      return fetch(event.request).then((response) => {
        // Only cache successful responses
        if (!response || response.status !== 200 || response.type !== 'basic') {
          return response;
        }

        // Clone and cache
        const responseToCache = response.clone();
        caches.open(CACHE_NAME).then((cache) => {
          cache.put(event.request, responseToCache);
        });

        return response;
      });
    })
  );
});

// Clean up old caches
self.addEventListener('activate', (event: ExtendableEvent) => {
  event.waitUntil(
    caches.keys().then((cacheNames) => {
      return Promise.all(
        cacheNames
          .filter((name) => name !== CACHE_NAME)
          .map((name) => caches.delete(name))
      );
    })
  );
});

async function computeHash(buffer: ArrayBuffer): Promise<string> {
  const hashBuffer = await crypto.subtle.digest('SHA-384', buffer);
  const hashBase64 = btoa(String.fromCharCode(...new Uint8Array(hashBuffer)));
  return `sha384-${hashBase64}`;
}
```

#### 6. Dependency Security

```json
// package.json - Security-focused configuration
{
  "scripts": {
    "security:audit": "npm audit --audit-level=moderate",
    "security:check": "npx snyk test",
    "security:update": "npm update --save",
    "preinstall": "npx npm-force-resolutions"
  },
  "resolutions": {
    // Force security patches for transitive dependencies
  },
  "overrides": {
    // npm 8+ override syntax
  }
}
```

```yaml
# .github/workflows/security.yml
name: Security Scan

on:
  push:
    branches: [main]
  pull_request:
  schedule:
    - cron: '0 0 * * 0'  # Weekly

jobs:
  audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Setup Node
        uses: actions/setup-node@v4
        with:
          node-version: '20'

      - name: Install dependencies
        run: npm ci

      - name: Run npm audit
        run: npm audit --audit-level=moderate

      - name: Run Snyk
        uses: snyk/actions/node@master
        env:
          SNYK_TOKEN: ${{ secrets.SNYK_TOKEN }}
```

### Privacy & Data Protection

#### User Data Handling

```typescript
// src/lib/privacy/dataManager.ts
interface UserDataManagement {
  exportUserData(): Promise<Blob>;
  deleteUserData(): Promise<void>;
  anonymizeHistory(): Promise<void>;
}

class PrivacyManager implements UserDataManagement {

  // GDPR: Right to data portability
  async exportUserData(): Promise<Blob> {
    const userData = {
      preferences: await this.getPreferences(),
      searchHistory: await this.getSearchHistory(),
      exportedAt: new Date().toISOString()
    };

    return new Blob(
      [JSON.stringify(userData, null, 2)],
      { type: 'application/json' }
    );
  }

  // GDPR: Right to erasure
  async deleteUserData(): Promise<void> {
    // Delete preferences
    localStorage.removeItem('liederkonkordanz-prefs');

    // Clear search history from IndexedDB
    await this.clearStore('searchHistory');

    // Clear any cached user-specific data
    const cache = await caches.open('liederkonkordanz-user');
    await cache.keys().then(keys =>
      Promise.all(keys.map(key => cache.delete(key)))
    );

    console.info('User data deleted');
  }

  // Anonymize search history (keep for analytics but remove identifiers)
  async anonymizeHistory(): Promise<void> {
    const history = await this.getSearchHistory();

    const anonymized = history.map(entry => ({
      ...entry,
      // Remove any potentially identifying information
      timestamp: this.roundToDay(entry.timestamp),
      // Keep only statistical data
      queryLength: entry.query.length,
      resultCount: entry.resultCount
    }));

    await this.replaceSearchHistory(anonymized);
  }

  private roundToDay(timestamp: number): number {
    const date = new Date(timestamp);
    date.setHours(0, 0, 0, 0);
    return date.getTime();
  }

  private async getPreferences(): Promise<any> {
    const stored = localStorage.getItem('liederkonkordanz-prefs');
    return stored ? JSON.parse(stored) : {};
  }

  private async getSearchHistory(): Promise<any[]> {
    // Implementation depends on storage structure
    return [];
  }

  private async clearStore(storeName: string): Promise<void> {
    // Clear IndexedDB store
  }

  private async replaceSearchHistory(history: any[]): Promise<void> {
    // Replace with anonymized version
  }
}

export const privacyManager = new PrivacyManager();
```

#### Privacy UI Component

```svelte
<!-- src/lib/components/settings/PrivacySettings.svelte -->
<script lang="ts">
  import { privacyManager } from '$lib/privacy/dataManager';

  let isDeleting = $state(false);
  let showConfirmation = $state(false);

  async function handleExport() {
    const blob = await privacyManager.exportUserData();
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'liederkonkordanz-meine-daten.json';
    a.click();
    URL.revokeObjectURL(url);
  }

  async function handleDelete() {
    if (!showConfirmation) {
      showConfirmation = true;
      return;
    }

    isDeleting = true;
    await privacyManager.deleteUserData();
    isDeleting = false;
    showConfirmation = false;
  }
</script>

<section aria-labelledby="privacy-heading">
  <h2 id="privacy-heading">Datenschutz</h2>

  <div class="privacy-actions">
    <button onclick={handleExport} class="button-secondary">
      Meine Daten exportieren
    </button>

    <button
      onclick={handleDelete}
      class="button-danger"
      disabled={isDeleting}
    >
      {#if showConfirmation}
        Wirklich loeschen? (Klicken zum Bestaetigen)
      {:else}
        Alle meine Daten loeschen
      {/if}
    </button>
  </div>

  <p class="privacy-note">
    Diese Anwendung speichert Ihre Daten nur lokal auf Ihrem Geraet.
    Es werden keine Daten an Server uebertragen.
  </p>
</section>
```

### Error Classes

```typescript
// src/lib/errors/securityErrors.ts
export class SecurityError extends Error {
  constructor(message: string, public readonly code: string) {
    super(message);
    this.name = 'SecurityError';
  }
}

export class ValidationError extends SecurityError {
  constructor(message: string, public readonly details: string[]) {
    super(message, 'VALIDATION_ERROR');
    this.name = 'ValidationError';
  }
}

export class IntegrityError extends SecurityError {
  constructor(message: string) {
    super(message, 'INTEGRITY_ERROR');
    this.name = 'IntegrityError';
  }
}

export class SanitizationError extends SecurityError {
  constructor(message: string) {
    super(message, 'SANITIZATION_ERROR');
    this.name = 'SanitizationError';
  }
}
```

## Consequences

### Positive

1. **Defense in Depth**: Multiple layers prevent single point of failure
2. **XSS Prevention**: CSP and DOMPurify block script injection
3. **Data Integrity**: Checksums detect tampering or corruption
4. **Privacy Compliance**: GDPR-ready data management
5. **Dependency Safety**: Automated vulnerability scanning

### Negative

1. **Performance Overhead**: Validation adds processing time
2. **Development Friction**: Must validate all inputs
3. **CSP Complexity**: Can break legitimate functionality
4. **Maintenance Burden**: Must update SRI hashes on each build

### Mitigations

- Cache validation results where safe
- Create validation utilities for common patterns
- Test CSP thoroughly before deployment
- Automate SRI hash generation in build

## Alternatives Considered

### Server-Side Validation Only

**Pros:**
- Simpler client code
- Centralized security logic

**Cons:**
- Requires server
- Breaks offline capability

**Why Rejected:** Offline-first requirement mandates client-side security.

### No Input Validation (Trust Browser)

**Pros:**
- Simpler implementation
- Better performance

**Cons:**
- XSS vulnerabilities
- Data corruption possible
- Audit failures

**Why Rejected:** Unacceptable security risk.

### Web Crypto API for Encryption

**Pros:**
- Data encrypted at rest
- Higher security for sensitive data

**Cons:**
- Key management complexity
- Performance overhead
- Recovery challenges

**Why Rejected:** Data is not sensitive enough to warrant encryption complexity.

## Implementation Checklist

- [ ] Implement CSP headers
- [ ] Add Zod validation schemas
- [ ] Integrate DOMPurify
- [ ] Implement secure storage manager
- [ ] Configure service worker with SRI
- [ ] Set up npm audit in CI
- [ ] Add privacy management UI
- [ ] Write security tests
- [ ] Document security practices

## References

- OWASP Web Security Testing Guide
- Content Security Policy Level 3 Specification
- Zod Documentation
- DOMPurify Documentation
- GDPR Article 17 (Right to Erasure)
- MDN Web Security Guidelines
