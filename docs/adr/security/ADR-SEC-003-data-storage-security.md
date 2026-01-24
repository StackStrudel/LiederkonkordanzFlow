# ADR-SEC-003: Data Storage Security

## Status
Accepted

## Date
2026-01-24

## Context

The LiederKonkordanz application stores data locally using browser storage APIs:
- **IndexedDB**: Primary storage for hymnbook data, Bible references, and vector embeddings
- **localStorage**: User preferences and application state
- **Cache API**: PWA cached resources for offline functionality

While the application does not handle sensitive personal data, security considerations remain important for:
- Data integrity (preventing tampering)
- Application availability (preventing DoS via storage corruption)
- Content safety (preventing XSS through stored content)

## Threat Model

### Attack Surface
| Vector | Risk Level | Description |
|--------|------------|-------------|
| XSS via Stored Data | HIGH | Malicious content stored and later rendered |
| Storage Quota DoS | MEDIUM | Exhausting storage to break application |
| Data Tampering | MEDIUM | Modifying stored data to inject content |
| CORS Bypass | LOW | Accessing data from other origins |
| Side-Channel Attacks | LOW | Timing attacks on storage operations |

### Data Classification

| Data Type | Sensitivity | Storage Location | Encryption Required |
|-----------|-------------|------------------|-------------------|
| Hymnbook Content | Low | IndexedDB | No |
| Bible References | Low | IndexedDB | No |
| Vector Embeddings | Low | IndexedDB | No |
| User Preferences | Low | localStorage | No |
| Application State | Low | localStorage | No |
| Cached Resources | Low | Cache API | No |

### Threat Actors
1. **XSS Attacker**: Injects malicious scripts that persist in storage
2. **Local Attacker**: Has physical access to user's device
3. **Malicious Extension**: Browser extension with storage access

## Decision

Implement storage security through data validation, integrity verification, and safe rendering practices.

### Security Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    Application Layer                             │
│  - Input validation before storage                               │
│  - Output encoding before rendering                              │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Data Access Layer                             │
│  - Schema validation                                             │
│  - Integrity verification                                        │
│  - Quota management                                              │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Storage Layer                                 │
│  - IndexedDB (structured data)                                   │
│  - localStorage (preferences)                                    │
│  - Cache API (PWA resources)                                     │
└─────────────────────────────────────────────────────────────────┘
```

## Implementation Guidelines

### 1. Secure Storage Service

```typescript
// src/services/storage/secure-storage.service.ts

import { z } from 'zod';
import Dexie from 'dexie';

/**
 * Security-hardened storage service for LiederKonkordanz
 * Provides validated, integrity-checked data access
 */

// Database schema
class LiederKonkordanzDB extends Dexie {
  hymnbooks!: Dexie.Table<StoredHymnbook, string>;
  hymns!: Dexie.Table<StoredHymn, string>;
  references!: Dexie.Table<StoredReference, string>;
  embeddings!: Dexie.Table<StoredEmbedding, string>;
  metadata!: Dexie.Table<StoredMetadata, string>;

  constructor() {
    super('LiederKonkordanzDB');

    this.version(1).stores({
      hymnbooks: 'id, title, createdAt',
      hymns: 'id, hymnbookId, number, [hymnbookId+number]',
      references: 'id, hymnId, book, chapter',
      embeddings: 'id, hymnId',
      metadata: 'key'
    });
  }
}

// Zod schemas for data validation
const StoredHymnbookSchema = z.object({
  id: z.string().uuid(),
  title: z.string().min(1).max(500),
  year: z.number().int().min(1400).max(2100).optional(),
  publisher: z.string().max(500).optional(),
  language: z.enum(['de', 'en', 'la', 'fr']).default('de'),
  createdAt: z.number(),
  updatedAt: z.number(),
  checksum: z.string().length(64), // SHA-256 hex
  hymnCount: z.number().int().nonnegative()
});

const StoredHymnSchema = z.object({
  id: z.string().uuid(),
  hymnbookId: z.string().uuid(),
  number: z.number().int().positive(),
  name: z.string().min(1).max(1000),
  author: z.string().max(500).optional(),
  composer: z.string().max(500).optional(),
  verses: z.array(z.object({
    number: z.number().int().positive(),
    lines: z.array(z.string().max(2000)).max(50)
  })).max(50),
  createdAt: z.number(),
  checksum: z.string().length(64)
});

const StoredReferenceSchema = z.object({
  id: z.string().uuid(),
  hymnId: z.string().uuid(),
  book: z.string().max(50),
  chapter: z.number().int().positive(),
  verse: z.number().int().positive(),
  verseEnd: z.number().int().positive().optional()
});

const StoredEmbeddingSchema = z.object({
  id: z.string().uuid(),
  hymnId: z.string().uuid(),
  vector: z.array(z.number()).length(384), // Typical embedding dimension
  model: z.string().max(100),
  createdAt: z.number()
});

type StoredHymnbook = z.infer<typeof StoredHymnbookSchema>;
type StoredHymn = z.infer<typeof StoredHymnSchema>;
type StoredReference = z.infer<typeof StoredReferenceSchema>;
type StoredEmbedding = z.infer<typeof StoredEmbeddingSchema>;

interface StoredMetadata {
  key: string;
  value: any;
  updatedAt: number;
}

export class SecureStorageService {
  private db: LiederKonkordanzDB;
  private readonly QUOTA_WARNING_THRESHOLD = 0.8; // 80% of quota
  private readonly QUOTA_CHECK_INTERVAL = 60000; // 1 minute

  constructor() {
    this.db = new LiederKonkordanzDB();
    this.startQuotaMonitoring();
  }

  /**
   * Store a hymnbook with validation and integrity check
   */
  async storeHymnbook(data: Omit<StoredHymnbook, 'checksum' | 'createdAt' | 'updatedAt'>): Promise<StoreResult> {
    try {
      // Generate timestamps
      const now = Date.now();

      // Compute checksum
      const checksum = await this.computeChecksum(JSON.stringify(data));

      // Prepare complete record
      const record: StoredHymnbook = {
        ...data,
        createdAt: now,
        updatedAt: now,
        checksum
      };

      // Validate against schema
      const validation = StoredHymnbookSchema.safeParse(record);
      if (!validation.success) {
        return {
          success: false,
          error: `Validation failed: ${validation.error.message}`
        };
      }

      // Check quota
      const quotaCheck = await this.checkQuota(JSON.stringify(record).length);
      if (!quotaCheck.sufficient) {
        return {
          success: false,
          error: 'Insufficient storage quota'
        };
      }

      // Store with transaction
      await this.db.transaction('rw', this.db.hymnbooks, async () => {
        await this.db.hymnbooks.put(validation.data);
      });

      return { success: true, id: record.id };
    } catch (error) {
      console.error('Storage error:', error);
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Storage failed'
      };
    }
  }

  /**
   * Retrieve a hymnbook with integrity verification
   */
  async getHymnbook(id: string): Promise<RetrieveResult<StoredHymnbook>> {
    try {
      // Validate ID format
      if (!this.isValidUUID(id)) {
        return { success: false, error: 'Invalid ID format' };
      }

      const record = await this.db.hymnbooks.get(id);

      if (!record) {
        return { success: false, error: 'Hymnbook not found' };
      }

      // Verify integrity
      const { checksum, ...dataForHash } = record;
      const computedChecksum = await this.computeChecksum(
        JSON.stringify(dataForHash)
      );

      if (computedChecksum !== checksum) {
        console.error('Data integrity check failed for hymnbook:', id);
        return {
          success: false,
          error: 'Data integrity verification failed. Data may have been tampered with.'
        };
      }

      // Validate schema (defense against corruption)
      const validation = StoredHymnbookSchema.safeParse(record);
      if (!validation.success) {
        return {
          success: false,
          error: 'Stored data does not match expected schema'
        };
      }

      return { success: true, data: validation.data };
    } catch (error) {
      console.error('Retrieval error:', error);
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Retrieval failed'
      };
    }
  }

  /**
   * Store a hymn with validation
   */
  async storeHymn(data: Omit<StoredHymn, 'checksum' | 'createdAt'>): Promise<StoreResult> {
    try {
      const now = Date.now();
      const checksum = await this.computeChecksum(JSON.stringify(data));

      const record: StoredHymn = {
        ...data,
        createdAt: now,
        checksum
      };

      // Sanitize text content before storage
      record.name = this.sanitizeText(record.name);
      if (record.author) record.author = this.sanitizeText(record.author);
      if (record.composer) record.composer = this.sanitizeText(record.composer);
      record.verses = record.verses.map(verse => ({
        ...verse,
        lines: verse.lines.map(line => this.sanitizeText(line))
      }));

      const validation = StoredHymnSchema.safeParse(record);
      if (!validation.success) {
        return {
          success: false,
          error: `Validation failed: ${validation.error.message}`
        };
      }

      await this.db.hymns.put(validation.data);
      return { success: true, id: record.id };
    } catch (error) {
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Storage failed'
      };
    }
  }

  /**
   * Store vector embedding with validation
   */
  async storeEmbedding(data: Omit<StoredEmbedding, 'createdAt'>): Promise<StoreResult> {
    try {
      const record: StoredEmbedding = {
        ...data,
        createdAt: Date.now()
      };

      const validation = StoredEmbeddingSchema.safeParse(record);
      if (!validation.success) {
        return {
          success: false,
          error: `Validation failed: ${validation.error.message}`
        };
      }

      // Validate vector values are finite numbers
      if (!record.vector.every(v => Number.isFinite(v))) {
        return {
          success: false,
          error: 'Embedding vector contains invalid values'
        };
      }

      await this.db.embeddings.put(validation.data);
      return { success: true, id: record.id };
    } catch (error) {
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Storage failed'
      };
    }
  }

  /**
   * Search hymns by text with safe rendering
   */
  async searchHymns(query: string, limit = 50): Promise<SearchResult<StoredHymn>> {
    try {
      // Sanitize and validate query
      const sanitizedQuery = this.sanitizeText(query).toLowerCase();
      if (sanitizedQuery.length < 2 || sanitizedQuery.length > 200) {
        return { success: false, error: 'Invalid query length' };
      }

      const results = await this.db.hymns
        .filter(hymn =>
          hymn.name.toLowerCase().includes(sanitizedQuery) ||
          hymn.verses.some(v =>
            v.lines.some(l => l.toLowerCase().includes(sanitizedQuery))
          )
        )
        .limit(limit)
        .toArray();

      // Validate each result before returning
      const validResults = results.filter(r =>
        StoredHymnSchema.safeParse(r).success
      );

      return { success: true, data: validResults };
    } catch (error) {
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Search failed'
      };
    }
  }

  /**
   * Delete hymnbook and all related data
   */
  async deleteHymnbook(id: string): Promise<DeleteResult> {
    try {
      if (!this.isValidUUID(id)) {
        return { success: false, error: 'Invalid ID format' };
      }

      await this.db.transaction('rw',
        [this.db.hymnbooks, this.db.hymns, this.db.references, this.db.embeddings],
        async () => {
          // Get all hymn IDs for this hymnbook
          const hymnIds = await this.db.hymns
            .where('hymnbookId')
            .equals(id)
            .primaryKeys();

          // Delete embeddings for these hymns
          await this.db.embeddings
            .where('hymnId')
            .anyOf(hymnIds)
            .delete();

          // Delete references for these hymns
          await this.db.references
            .where('hymnId')
            .anyOf(hymnIds)
            .delete();

          // Delete hymns
          await this.db.hymns
            .where('hymnbookId')
            .equals(id)
            .delete();

          // Delete hymnbook
          await this.db.hymnbooks.delete(id);
        }
      );

      return { success: true };
    } catch (error) {
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Delete failed'
      };
    }
  }

  /**
   * Get storage statistics
   */
  async getStorageStats(): Promise<StorageStats> {
    const [hymnbookCount, hymnCount, embeddingCount] = await Promise.all([
      this.db.hymnbooks.count(),
      this.db.hymns.count(),
      this.db.embeddings.count()
    ]);

    let quotaUsed = 0;
    let quotaTotal = 0;

    if ('storage' in navigator && 'estimate' in navigator.storage) {
      const estimate = await navigator.storage.estimate();
      quotaUsed = estimate.usage || 0;
      quotaTotal = estimate.quota || 0;
    }

    return {
      hymnbookCount,
      hymnCount,
      embeddingCount,
      quotaUsed,
      quotaTotal,
      quotaPercentage: quotaTotal > 0 ? (quotaUsed / quotaTotal) * 100 : 0
    };
  }

  /**
   * Clear all data (with confirmation requirement)
   */
  async clearAllData(confirmationToken: string): Promise<DeleteResult> {
    // Require a specific token to prevent accidental deletion
    const expectedToken = await this.computeChecksum(
      `clear-all-${new Date().toISOString().split('T')[0]}`
    );

    if (confirmationToken !== expectedToken.substring(0, 16)) {
      return {
        success: false,
        error: 'Invalid confirmation token'
      };
    }

    try {
      await this.db.transaction('rw',
        [this.db.hymnbooks, this.db.hymns, this.db.references, this.db.embeddings, this.db.metadata],
        async () => {
          await this.db.hymnbooks.clear();
          await this.db.hymns.clear();
          await this.db.references.clear();
          await this.db.embeddings.clear();
          await this.db.metadata.clear();
        }
      );

      return { success: true };
    } catch (error) {
      return {
        success: false,
        error: error instanceof Error ? error.message : 'Clear failed'
      };
    }
  }

  // Private helper methods

  private async computeChecksum(data: string): Promise<string> {
    const encoder = new TextEncoder();
    const dataBuffer = encoder.encode(data);
    const hashBuffer = await crypto.subtle.digest('SHA-256', dataBuffer);
    const hashArray = Array.from(new Uint8Array(hashBuffer));
    return hashArray.map(b => b.toString(16).padStart(2, '0')).join('');
  }

  private sanitizeText(text: string): string {
    return text
      // Remove null bytes
      .replace(/\x00/g, '')
      // Remove other control characters except newline and tab
      .replace(/[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]/g, '')
      // Trim whitespace
      .trim();
  }

  private isValidUUID(id: string): boolean {
    const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    return uuidRegex.test(id);
  }

  private async checkQuota(additionalBytes: number): Promise<{ sufficient: boolean; message?: string }> {
    if ('storage' in navigator && 'estimate' in navigator.storage) {
      try {
        const estimate = await navigator.storage.estimate();
        const available = (estimate.quota || 0) - (estimate.usage || 0);

        if (available < additionalBytes + (5 * 1024 * 1024)) { // 5MB buffer
          return {
            sufficient: false,
            message: 'Insufficient storage space'
          };
        }
      } catch (error) {
        console.warn('Quota check failed:', error);
      }
    }
    return { sufficient: true };
  }

  private startQuotaMonitoring(): void {
    setInterval(async () => {
      const stats = await this.getStorageStats();
      if (stats.quotaPercentage > this.QUOTA_WARNING_THRESHOLD * 100) {
        console.warn(`Storage quota usage: ${stats.quotaPercentage.toFixed(1)}%`);
        // Dispatch custom event for UI notification
        window.dispatchEvent(new CustomEvent('storage-quota-warning', {
          detail: { percentage: stats.quotaPercentage }
        }));
      }
    }, this.QUOTA_CHECK_INTERVAL);
  }
}

// Type definitions
interface StoreResult {
  success: boolean;
  id?: string;
  error?: string;
}

interface RetrieveResult<T> {
  success: boolean;
  data?: T;
  error?: string;
}

interface SearchResult<T> {
  success: boolean;
  data?: T[];
  error?: string;
}

interface DeleteResult {
  success: boolean;
  error?: string;
}

interface StorageStats {
  hymnbookCount: number;
  hymnCount: number;
  embeddingCount: number;
  quotaUsed: number;
  quotaTotal: number;
  quotaPercentage: number;
}

export const secureStorage = new SecureStorageService();
```

### 2. Safe Content Rendering

```typescript
// src/utils/safe-render.ts

import DOMPurify from 'dompurify';

/**
 * Safe text rendering utilities
 * Prevents XSS through stored content
 */

// Configure DOMPurify for strict text-only output
const textOnlyConfig: DOMPurify.Config = {
  ALLOWED_TAGS: [], // No HTML tags allowed
  ALLOWED_ATTR: [],
  KEEP_CONTENT: true
};

// Configure DOMPurify for limited formatting (bold, italic only)
const limitedFormattingConfig: DOMPurify.Config = {
  ALLOWED_TAGS: ['b', 'i', 'em', 'strong', 'br'],
  ALLOWED_ATTR: [],
  KEEP_CONTENT: true
};

/**
 * Sanitize content to plain text only
 */
export function sanitizeToText(content: string): string {
  if (!content) return '';

  // First pass: DOMPurify
  let sanitized = DOMPurify.sanitize(content, textOnlyConfig);

  // Second pass: Entity decode and remove remaining entities
  const textarea = document.createElement('textarea');
  textarea.innerHTML = sanitized;
  sanitized = textarea.value;

  // Third pass: Remove any remaining < > to prevent reconstruction
  sanitized = sanitized.replace(/[<>]/g, '');

  return sanitized;
}

/**
 * Sanitize content allowing minimal formatting
 */
export function sanitizeWithFormatting(content: string): string {
  if (!content) return '';
  return DOMPurify.sanitize(content, limitedFormattingConfig);
}

/**
 * Safe interpolation for template strings
 * Escapes HTML entities
 */
export function escapeHtml(text: string): string {
  const div = document.createElement('div');
  div.textContent = text;
  return div.innerHTML;
}

/**
 * Safe React text rendering component wrapper
 */
export function SafeText({ children }: { children: string }): JSX.Element {
  return <>{sanitizeToText(children)}</>;
}

/**
 * Validate that content contains no script/event handlers
 */
export function isContentSafe(content: string): boolean {
  if (!content) return true;

  const dangerousPatterns = [
    /<script/i,
    /javascript:/i,
    /on\w+\s*=/i,
    /<iframe/i,
    /<object/i,
    /<embed/i,
    /<form/i,
    /<input/i,
    /<link/i,
    /<meta/i,
    /<style/i,
    /expression\s*\(/i,
    /url\s*\(/i,
    /data:/i
  ];

  return !dangerousPatterns.some(pattern => pattern.test(content));
}
```

### 3. Secure localStorage Wrapper

```typescript
// src/services/storage/secure-local-storage.ts

import { z } from 'zod';

/**
 * Type-safe, validated localStorage wrapper
 */

// Define allowed preferences schema
const UserPreferencesSchema = z.object({
  theme: z.enum(['light', 'dark', 'system']).default('system'),
  language: z.enum(['de', 'en']).default('de'),
  fontSize: z.enum(['small', 'medium', 'large']).default('medium'),
  lastOpenedHymnbook: z.string().uuid().optional(),
  searchHistory: z.array(z.string().max(200)).max(20).default([]),
  favoriteHymns: z.array(z.string().uuid()).max(100).default([])
});

type UserPreferences = z.infer<typeof UserPreferencesSchema>;

const STORAGE_KEY = 'liederkonkordanz_preferences';
const STORAGE_VERSION = 1;

interface StorageWrapper {
  version: number;
  data: UserPreferences;
  updatedAt: number;
}

export class SecureLocalStorage {
  private cache: UserPreferences | null = null;

  /**
   * Get user preferences with validation
   */
  getPreferences(): UserPreferences {
    if (this.cache) return this.cache;

    try {
      const stored = localStorage.getItem(STORAGE_KEY);
      if (!stored) {
        return this.getDefaultPreferences();
      }

      const parsed = JSON.parse(stored) as StorageWrapper;

      // Version check
      if (parsed.version !== STORAGE_VERSION) {
        console.warn('Storage version mismatch, migrating...');
        return this.migratePreferences(parsed);
      }

      // Validate data
      const validation = UserPreferencesSchema.safeParse(parsed.data);
      if (!validation.success) {
        console.error('Invalid stored preferences:', validation.error);
        return this.getDefaultPreferences();
      }

      this.cache = validation.data;
      return validation.data;
    } catch (error) {
      console.error('Error reading preferences:', error);
      return this.getDefaultPreferences();
    }
  }

  /**
   * Update preferences with validation
   */
  setPreferences(updates: Partial<UserPreferences>): boolean {
    try {
      const current = this.getPreferences();
      const updated = { ...current, ...updates };

      // Validate complete object
      const validation = UserPreferencesSchema.safeParse(updated);
      if (!validation.success) {
        console.error('Invalid preference update:', validation.error);
        return false;
      }

      const wrapper: StorageWrapper = {
        version: STORAGE_VERSION,
        data: validation.data,
        updatedAt: Date.now()
      };

      localStorage.setItem(STORAGE_KEY, JSON.stringify(wrapper));
      this.cache = validation.data;
      return true;
    } catch (error) {
      console.error('Error saving preferences:', error);
      return false;
    }
  }

  /**
   * Add to search history (with sanitization)
   */
  addSearchHistory(query: string): void {
    const sanitized = query
      .replace(/[<>]/g, '')
      .trim()
      .substring(0, 200);

    if (!sanitized) return;

    const prefs = this.getPreferences();
    const history = [sanitized, ...prefs.searchHistory.filter(h => h !== sanitized)].slice(0, 20);
    this.setPreferences({ searchHistory: history });
  }

  /**
   * Clear all stored preferences
   */
  clearPreferences(): void {
    try {
      localStorage.removeItem(STORAGE_KEY);
      this.cache = null;
    } catch (error) {
      console.error('Error clearing preferences:', error);
    }
  }

  private getDefaultPreferences(): UserPreferences {
    return UserPreferencesSchema.parse({});
  }

  private migratePreferences(old: StorageWrapper): UserPreferences {
    // Handle migrations from older versions
    // For now, just return defaults
    const defaults = this.getDefaultPreferences();
    this.setPreferences(defaults);
    return defaults;
  }
}

export const secureLocalStorage = new SecureLocalStorage();
```

## Security Testing Requirements

### Unit Tests

```typescript
// src/services/storage/__tests__/secure-storage.test.ts

describe('SecureStorageService', () => {
  describe('Data Integrity', () => {
    it('should detect tampered data', async () => {
      const storage = new SecureStorageService();

      // Store valid data
      const result = await storage.storeHymnbook({
        id: crypto.randomUUID(),
        title: 'Test Hymnbook',
        language: 'de',
        hymnCount: 0
      });
      expect(result.success).toBe(true);

      // Tamper with stored data directly
      const db = new LiederKonkordanzDB();
      const stored = await db.hymnbooks.get(result.id!);
      stored!.title = 'Tampered Title';
      await db.hymnbooks.put(stored!);

      // Retrieve should fail integrity check
      const retrieved = await storage.getHymnbook(result.id!);
      expect(retrieved.success).toBe(false);
      expect(retrieved.error).toContain('integrity');
    });

    it('should validate UUID format', async () => {
      const storage = new SecureStorageService();

      const result = await storage.getHymnbook('invalid-id');
      expect(result.success).toBe(false);
      expect(result.error).toContain('Invalid ID');
    });
  });

  describe('Content Sanitization', () => {
    it('should remove null bytes from stored text', async () => {
      const storage = new SecureStorageService();

      const result = await storage.storeHymn({
        id: crypto.randomUUID(),
        hymnbookId: crypto.randomUUID(),
        number: 1,
        name: 'Test\x00Name',
        verses: []
      });

      expect(result.success).toBe(true);

      const db = new LiederKonkordanzDB();
      const stored = await db.hymns.get(result.id!);
      expect(stored!.name).not.toContain('\x00');
    });

    it('should validate embedding vectors', async () => {
      const storage = new SecureStorageService();

      const result = await storage.storeEmbedding({
        id: crypto.randomUUID(),
        hymnId: crypto.randomUUID(),
        vector: [NaN, Infinity, -Infinity, ...new Array(381).fill(0)],
        model: 'test-model'
      });

      expect(result.success).toBe(false);
      expect(result.error).toContain('invalid values');
    });
  });

  describe('Quota Management', () => {
    it('should warn when quota is near limit', async () => {
      const warningHandler = jest.fn();
      window.addEventListener('storage-quota-warning', warningHandler);

      // Simulate quota warning
      jest.spyOn(navigator.storage, 'estimate').mockResolvedValue({
        quota: 100 * 1024 * 1024,
        usage: 85 * 1024 * 1024
      });

      const storage = new SecureStorageService();
      await new Promise(resolve => setTimeout(resolve, 100));

      // Trigger quota check manually or wait for interval
      expect(warningHandler).toHaveBeenCalled();
    });
  });
});

describe('Safe Content Rendering', () => {
  it('should strip all HTML tags', () => {
    const input = '<script>alert("xss")</script><b>Bold</b>';
    const output = sanitizeToText(input);
    expect(output).not.toContain('<');
    expect(output).not.toContain('>');
    expect(output).not.toContain('script');
  });

  it('should detect dangerous content', () => {
    expect(isContentSafe('Normal text')).toBe(true);
    expect(isContentSafe('<script>alert(1)</script>')).toBe(false);
    expect(isContentSafe('onclick=alert(1)')).toBe(false);
    expect(isContentSafe('javascript:void(0)')).toBe(false);
  });
});
```

## Consequences

### Positive
- Data integrity verification prevents tampering
- Schema validation ensures data consistency
- Sanitization prevents XSS through stored content
- Quota monitoring prevents storage exhaustion
- Type-safe API prevents developer errors

### Negative
- Checksum computation adds overhead
- Strict validation may reject edge-case data
- IndexedDB has browser-specific limitations

### Mitigation of Negatives
- Checksums computed only on write, verified on read
- Clear error messages for validation failures
- Fallback strategies for storage limitations

## References

- IndexedDB Security Model: https://developer.mozilla.org/en-US/docs/Web/API/IndexedDB_API/Using_IndexedDB#security
- Storage API: https://developer.mozilla.org/en-US/docs/Web/API/Storage_API
- DOMPurify: https://github.com/cure53/DOMPurify
- CWE-79: Improper Neutralization of Input During Web Page Generation: https://cwe.mitre.org/data/definitions/79.html
