# ADR-003: Data Persistence Strategy

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application must persist various types of data in the browser environment while maintaining offline capability:

### Data Types and Characteristics

| Data Type | Size Estimate | Access Pattern | Mutability |
|-----------|---------------|----------------|------------|
| Hymn Texts (XML) | 5-10 MB | Sequential load, random read | Static |
| Bible Verses (XML) | 3-5 MB | Sequential load, random read | Static |
| Concordance Data (XML) | 2-3 MB | Sequential load, indexed query | Static |
| Vector Embeddings | 50-150 MB | Bulk write, random read | Static (per version) |
| HNSW Index | 20-50 MB | Load once, frequent search | Static (per version) |
| User Preferences | <1 KB | Frequent read/write | Dynamic |
| Search History | <100 KB | Append, recent read | Dynamic |
| Export Cache | Variable | Write once, read once | Temporary |

### Requirements

1. **Offline-First**: All data must be accessible without network
2. **Performance**: Sub-100ms data retrieval for search operations
3. **Capacity**: Handle 200+ MB of total data
4. **Reliability**: Survive browser restarts, handle storage quota
5. **Querying**: Support both key-value lookup and range/filter queries
6. **Binary Data**: Efficiently store Float32Arrays for vectors

## Decision

**We will implement a Multi-Tier Storage Architecture using IndexedDB as the primary store, with localStorage for lightweight settings and Cache API for XML assets.**

### Storage Architecture

```
+------------------------------------------------------------------+
|                        Storage Manager                            |
|         (Unified API, quota management, fallback handling)        |
+------------------------------------------------------------------+
         |                    |                    |
         v                    v                    v
+------------------+  +------------------+  +------------------+
|   IndexedDB      |  |   Cache API      |  |   localStorage   |
|                  |  |                  |  |                  |
| - Embeddings     |  | - XML Sources    |  | - User Prefs     |
| - HNSW Index     |  | - Static Assets  |  | - UI State       |
| - Parsed Hymns   |  | - Model Files    |  | - Feature Flags  |
| - Parsed Verses  |  |                  |  |                  |
| - Search History |  |                  |  |                  |
+------------------+  +------------------+  +------------------+
```

### IndexedDB Schema Design

```typescript
// Database configuration
const DB_CONFIG = {
  name: 'liederkonkordanz',
  version: 1,
  stores: {
    hymns: {
      keyPath: 'id',
      indexes: [
        { name: 'byHymnbook', keyPath: 'hymnbookId' },
        { name: 'byNumber', keyPath: ['hymnbookId', 'number'] },
        { name: 'byFirstLine', keyPath: 'firstLine' }
      ]
    },
    verses: {
      keyPath: 'id',  // e.g., "gen-1-1"
      indexes: [
        { name: 'byBook', keyPath: 'book' },
        { name: 'byChapter', keyPath: ['book', 'chapter'] }
      ]
    },
    concordance: {
      keyPath: 'id',
      indexes: [
        { name: 'byKeyword', keyPath: 'keyword' },
        { name: 'byVerse', keyPath: 'verseId' },
        { name: 'byHymn', keyPath: 'hymnId' }
      ]
    },
    embeddings: {
      keyPath: 'id',
      indexes: [
        { name: 'byType', keyPath: 'type' },
        { name: 'byVersion', keyPath: 'modelVersion' }
      ]
    },
    vectorIndex: {
      keyPath: 'id'  // Single record: serialized HNSW
    },
    searchHistory: {
      keyPath: 'id',
      indexes: [
        { name: 'byTimestamp', keyPath: 'timestamp' }
      ]
    },
    metadata: {
      keyPath: 'key'  // Version info, checksums, etc.
    }
  }
};
```

### Entity Schemas

```typescript
// Hymn entity
interface HymnRecord {
  id: string;              // "egb-123" (hymnbook-number)
  hymnbookId: string;      // "egb", "gl", etc.
  number: number;
  title: string;
  firstLine: string;
  text: string;            // Full text for search
  stanzas: Stanza[];
  author?: string;
  year?: number;
  melodyRef?: string;
  xmlSource: string;       // Original XML for reference
}

// Bible verse entity
interface VerseRecord {
  id: string;              // "gen-1-1"
  book: string;            // "genesis"
  bookAbbrev: string;      // "Gen"
  chapter: number;
  verse: number;
  text: string;
  xmlSource: string;
}

// Embedding entity
interface EmbeddingRecord {
  id: string;              // Same as hymn/verse ID
  type: 'hymn' | 'verse';
  embedding: ArrayBuffer;  // Float32Array as ArrayBuffer
  dimension: number;
  modelVersion: string;
  createdAt: number;
}

// HNSW index record
interface VectorIndexRecord {
  id: 'primary';
  indexData: ArrayBuffer;  // Serialized HNSW
  idMapping: string[];     // Index position to entity ID
  config: HNSWConfig;
  version: number;
  createdAt: number;
}
```

### Storage Manager Implementation

```typescript
class StorageManager {
  private db: IDBDatabase | null = null;
  private cache: Cache | null = null;

  async initialize(): Promise<void> {
    // Open IndexedDB
    this.db = await this.openDatabase();

    // Open Cache API
    this.cache = await caches.open('liederkonkordanz-v1');

    // Check storage quota
    await this.checkQuota();
  }

  private async openDatabase(): Promise<IDBDatabase> {
    return new Promise((resolve, reject) => {
      const request = indexedDB.open(DB_CONFIG.name, DB_CONFIG.version);

      request.onupgradeneeded = (event) => {
        const db = (event.target as IDBOpenDBRequest).result;
        this.createStores(db);
      };

      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }

  async checkQuota(): Promise<StorageQuotaInfo> {
    if ('storage' in navigator && 'estimate' in navigator.storage) {
      const estimate = await navigator.storage.estimate();
      return {
        usage: estimate.usage || 0,
        quota: estimate.quota || 0,
        percentUsed: ((estimate.usage || 0) / (estimate.quota || 1)) * 100
      };
    }
    return { usage: 0, quota: Infinity, percentUsed: 0 };
  }

  async requestPersistence(): Promise<boolean> {
    if ('storage' in navigator && 'persist' in navigator.storage) {
      return navigator.storage.persist();
    }
    return false;
  }
}
```

### XML Parsing and Caching Strategy

```typescript
class XMLDataLoader {
  constructor(
    private storage: StorageManager,
    private cache: Cache
  ) {}

  async loadHymnbook(url: string, hymnbookId: string): Promise<HymnRecord[]> {
    // Check if already parsed in IndexedDB
    const cached = await this.storage.getHymnsByBook(hymnbookId);
    if (cached.length > 0) {
      return cached;
    }

    // Fetch XML (from Cache API if available)
    const xml = await this.fetchXML(url);

    // Parse in Web Worker to avoid blocking UI
    const hymns = await this.parseInWorker(xml, hymnbookId);

    // Store parsed records
    await this.storage.bulkPutHymns(hymns);

    return hymns;
  }

  private async fetchXML(url: string): Promise<string> {
    // Try cache first
    const cachedResponse = await this.cache.match(url);
    if (cachedResponse) {
      return cachedResponse.text();
    }

    // Fetch from network
    const response = await fetch(url);

    // Cache for offline
    await this.cache.put(url, response.clone());

    return response.text();
  }

  private async parseInWorker(
    xml: string,
    hymnbookId: string
  ): Promise<HymnRecord[]> {
    return new Promise((resolve) => {
      const worker = new Worker('/workers/xml-parser.js');
      worker.postMessage({ xml, hymnbookId, type: 'hymnbook' });
      worker.onmessage = (e) => {
        resolve(e.data.hymns);
        worker.terminate();
      };
    });
  }
}
```

### Vector Storage Optimization

```typescript
class VectorStorage {
  constructor(private db: IDBDatabase) {}

  // Store embeddings efficiently using ArrayBuffer
  async storeEmbeddings(
    embeddings: Map<string, Float32Array>,
    modelVersion: string
  ): Promise<void> {
    const tx = this.db.transaction('embeddings', 'readwrite');
    const store = tx.objectStore('embeddings');

    const records: EmbeddingRecord[] = [];

    for (const [id, embedding] of embeddings) {
      records.push({
        id,
        type: id.includes('-') && !isNaN(parseInt(id.split('-')[1]))
          ? 'verse'
          : 'hymn',
        embedding: embedding.buffer,
        dimension: embedding.length,
        modelVersion,
        createdAt: Date.now()
      });
    }

    // Batch insert for performance
    for (const record of records) {
      store.put(record);
    }

    await new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = reject;
    });
  }

  // Load embeddings into Float32Arrays
  async loadEmbeddings(type?: 'hymn' | 'verse'): Promise<Map<string, Float32Array>> {
    const tx = this.db.transaction('embeddings', 'readonly');
    const store = tx.objectStore('embeddings');

    let request: IDBRequest;
    if (type) {
      const index = store.index('byType');
      request = index.getAll(type);
    } else {
      request = store.getAll();
    }

    return new Promise((resolve, reject) => {
      request.onsuccess = () => {
        const map = new Map<string, Float32Array>();
        for (const record of request.result) {
          map.set(record.id, new Float32Array(record.embedding));
        }
        resolve(map);
      };
      request.onerror = reject;
    });
  }
}
```

### localStorage Usage (Settings Only)

```typescript
interface UserPreferences {
  theme: 'light' | 'dark' | 'system';
  defaultHymnbook: string;
  searchResultsPerPage: number;
  showVerseNumbers: boolean;
  exportFormat: 'csv' | 'html';
}

class PreferencesManager {
  private readonly KEY = 'liederkonkordanz-prefs';

  load(): UserPreferences {
    const stored = localStorage.getItem(this.KEY);
    if (stored) {
      return JSON.parse(stored);
    }
    return this.getDefaults();
  }

  save(prefs: UserPreferences): void {
    localStorage.setItem(this.KEY, JSON.stringify(prefs));
  }

  private getDefaults(): UserPreferences {
    return {
      theme: 'system',
      defaultHymnbook: 'egb',
      searchResultsPerPage: 25,
      showVerseNumbers: true,
      exportFormat: 'csv'
    };
  }
}
```

## Consequences

### Positive

1. **Robust Offline Support**: All data persisted locally survives browser restarts
2. **Good Performance**: IndexedDB provides fast key and index-based lookups
3. **Efficient Binary Storage**: ArrayBuffer support for vector data
4. **Quota Management**: Can monitor and manage storage usage
5. **Appropriate Tool for Each Job**: XML caching, vector storage, and settings each use optimal storage

### Negative

1. **Complexity**: Multiple storage APIs to manage
2. **Browser Variations**: IndexedDB behavior varies slightly across browsers
3. **No Native Vector Search**: Must load index into memory for HNSW operations
4. **Limited Query Capability**: No SQL-like joins or complex queries

### Mitigations

- Unified StorageManager abstracts differences
- Test across all target browsers
- Design data model to minimize complex queries
- Load HNSW index once at startup

## Alternatives Considered

### sql.js (SQLite in Browser)

**Pros:**
- Full SQL query capability
- Familiar relational model
- Single file persistence

**Cons:**
- Large WASM bundle (~1MB)
- Manual persistence to IndexedDB required
- Overhead for simple key-value access

**Why Rejected:** Added complexity without proportional benefit for our access patterns.

### Dexie.js Wrapper

**Pros:**
- Cleaner API than raw IndexedDB
- Promise-based
- Good TypeScript support

**Cons:**
- Additional dependency
- May not support all our optimization needs

**Status:** Could be adopted later if IndexedDB complexity becomes problematic.

### localStorage Only

**Pros:**
- Simple synchronous API
- Universal support

**Cons:**
- 5-10MB limit
- String-only storage (inefficient for binary)
- No indexing

**Why Rejected:** Insufficient capacity for vector data.

### Origin Private File System (OPFS)

**Pros:**
- File-system-like API
- Good for large files
- Better for streaming

**Cons:**
- Limited browser support
- More complex than IndexedDB
- Less suitable for structured queries

**Why Rejected:** IndexedDB is more mature and widely supported.

## Implementation Notes

### Error Handling

```typescript
class StorageError extends Error {
  constructor(
    message: string,
    public readonly code: StorageErrorCode,
    public readonly original?: Error
  ) {
    super(message);
  }
}

enum StorageErrorCode {
  QUOTA_EXCEEDED = 'QUOTA_EXCEEDED',
  NOT_FOUND = 'NOT_FOUND',
  CORRUPTION = 'CORRUPTION',
  VERSION_MISMATCH = 'VERSION_MISMATCH'
}
```

### Migration Strategy

```typescript
// Handle schema upgrades
request.onupgradeneeded = (event) => {
  const db = (event.target as IDBOpenDBRequest).result;
  const oldVersion = event.oldVersion;

  if (oldVersion < 1) {
    // Initial schema
    this.createStoresV1(db);
  }
  if (oldVersion < 2) {
    // Future migration
    this.migrateToV2(db);
  }
};
```

### Quota Management

```typescript
async function ensureStorageSpace(required: number): Promise<boolean> {
  const { usage, quota } = await navigator.storage.estimate();
  const available = (quota || 0) - (usage || 0);

  if (available < required) {
    // Try to free space
    await clearOldCaches();
    await clearOldSearchHistory();

    const newEstimate = await navigator.storage.estimate();
    return ((newEstimate.quota || 0) - (newEstimate.usage || 0)) >= required;
  }

  return true;
}
```

## References

- MDN IndexedDB API
- W3C Indexed Database API 3.0
- Web Storage API Specification
- Cache API Specification
