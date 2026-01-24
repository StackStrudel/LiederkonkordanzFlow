# ADR-002: Embedding and Vector Search Strategy

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application requires semantic search capabilities to find thematically related hymns when users search with Bible verses or keywords. This requires:

1. **Text Embeddings**: Converting hymn texts, Bible verses, and search queries into vector representations
2. **Similarity Search**: Efficiently finding the most similar vectors to a query
3. **Offline Operation**: All functionality must work without network access
4. **Performance**: Search should feel instantaneous (<100ms for typical queries)
5. **German Language Support**: Embeddings must handle German text effectively
6. **Resource Constraints**: Browser memory and storage limitations

### Data Volume Estimates

- ~2,000 hymns across multiple hymnbooks
- ~31,000 Bible verses (Luther 1912)
- ~50,000 concordance entries
- Target embedding dimension: 384-768
- Estimated storage: 50-200MB for all vectors

## Decision

**We will implement a Hybrid Local-First Embedding Strategy with HNSW Indexing.**

### Architecture Overview

```
+-------------------+     +-------------------+     +-------------------+
|  Transformers.js  |     |  Fallback: ONNX   |     |  Optional: Cloud  |
|  (Primary Local)  |     |  Runtime (Local)  |     |  API (Online)     |
+-------------------+     +-------------------+     +-------------------+
         |                         |                         |
         v                         v                         v
+--------------------------------------------------------------------+
|                    Embedding Abstraction Layer                       |
|              (EmbeddingPort with automatic fallback)                |
+--------------------------------------------------------------------+
         |
         v
+--------------------------------------------------------------------+
|                         HNSW Vector Index                           |
|              (hnswlib-wasm / custom implementation)                 |
+--------------------------------------------------------------------+
         |
         v
+--------------------------------------------------------------------+
|                     IndexedDB Persistence                           |
|              (Cached embeddings + serialized index)                 |
+--------------------------------------------------------------------+
```

### Component Decisions

#### 1. Primary Embedding Model: Transformers.js with Multilingual Model

```typescript
// Model selection for German text
const MODEL_OPTIONS = {
  primary: 'Xenova/multilingual-e5-small',     // 384 dims, 118MB, excellent German
  lightweight: 'Xenova/paraphrase-multilingual-MiniLM-L12-v2', // 384 dims, 135MB
  fallback: 'Xenova/all-MiniLM-L6-v2'          // 384 dims, 23MB, English-focused
};
```

**Rationale:**
- Runs entirely in browser via WebAssembly
- No network required after initial model download
- Good German language support with multilingual models
- Reasonable model sizes for browser caching

#### 2. HNSW Index Configuration

```typescript
interface HNSWConfig {
  space: 'cosine';           // Cosine similarity for text embeddings
  dim: 384;                  // Match embedding dimension
  maxElements: 100000;       // Room for growth
  M: 16;                     // Connections per layer (balanced)
  efConstruction: 200;       // Build quality (higher = better, slower build)
  efSearch: 50;              // Search quality (adjustable at runtime)
}
```

**Search Performance Targets:**
- Index build: <30 seconds for full corpus
- Query time: <10ms for top-50 results
- Memory: <100MB for index structure

#### 3. Embedding Generation Strategy

```typescript
// Chunked processing to avoid UI blocking
async function generateEmbeddings(
  texts: string[],
  onProgress: (progress: number) => void
): Promise<Float32Array[]> {
  const BATCH_SIZE = 32;
  const embeddings: Float32Array[] = [];

  for (let i = 0; i < texts.length; i += BATCH_SIZE) {
    const batch = texts.slice(i, i + BATCH_SIZE);
    const batchEmbeddings = await embeddingModel.encode(batch);
    embeddings.push(...batchEmbeddings);

    onProgress((i + batch.length) / texts.length);

    // Yield to UI thread
    await new Promise(resolve => setTimeout(resolve, 0));
  }

  return embeddings;
}
```

#### 4. Vector Search Integration

```typescript
interface VectorSearchResult {
  id: string;
  score: number;           // 0-1, higher is more similar
  distance: number;        // Raw distance metric
}

class HNSWVectorIndex implements VectorIndexPort {
  async search(
    queryVector: Float32Array,
    k: number = 50,
    threshold: number = 0.3
  ): Promise<VectorSearchResult[]> {
    const results = await this.index.searchKnn(queryVector, k);

    return results
      .filter(r => r.score >= threshold)
      .map(r => ({
        id: this.idMap.get(r.index),
        score: 1 - r.distance,  // Convert distance to similarity
        distance: r.distance
      }));
  }
}
```

### Offline Caching Strategy

```typescript
// Progressive caching levels
enum CacheLevel {
  NONE = 0,           // Fresh install
  MODEL_CACHED = 1,   // Embedding model downloaded
  INDEX_PARTIAL = 2,  // Some embeddings generated
  INDEX_COMPLETE = 3, // Full index ready
  OPTIMIZED = 4       // Compressed and optimized
}

interface CacheMetadata {
  level: CacheLevel;
  modelVersion: string;
  embeddingsCount: number;
  lastUpdated: Date;
  indexChecksum: string;
}
```

### Model Loading Strategy

```typescript
class EmbeddingService implements EmbeddingPort {
  private model: Pipeline | null = null;
  private loadingPromise: Promise<void> | null = null;

  async initialize(): Promise<void> {
    if (this.loadingPromise) return this.loadingPromise;

    this.loadingPromise = this.loadModel();
    return this.loadingPromise;
  }

  private async loadModel(): Promise<void> {
    // Try models in order of preference
    const models = [
      'Xenova/multilingual-e5-small',
      'Xenova/paraphrase-multilingual-MiniLM-L12-v2',
      'Xenova/all-MiniLM-L6-v2'
    ];

    for (const modelName of models) {
      try {
        this.model = await pipeline('feature-extraction', modelName, {
          quantized: true,  // Use quantized for smaller size
          progress_callback: this.onLoadProgress
        });
        return;
      } catch (error) {
        console.warn(`Failed to load ${modelName}, trying fallback`);
      }
    }

    throw new Error('No embedding model could be loaded');
  }
}
```

## Consequences

### Positive

1. **Full Offline Capability**: After initial setup, no network required
2. **Fast Search**: HNSW provides O(log n) search complexity
3. **German Support**: Multilingual models handle German effectively
4. **Scalable**: Can handle growth in hymn corpus
5. **Progressive Enhancement**: Works with partial cache, improves over time

### Negative

1. **Initial Download**: 100-200MB for model + data (one-time)
2. **First-Run Delay**: Index building takes 20-30 seconds
3. **Memory Usage**: ~150-250MB during active search
4. **Browser Compatibility**: Requires modern browser with WebAssembly

### Mitigations

- Show progress indicators during initial setup
- Cache aggressively with versioned storage
- Provide "lite mode" with simpler search as fallback
- Implement background index building

## Alternatives Considered

### Cloud-Only Embedding API (OpenAI, Cohere)

**Pros:**
- No local model management
- Potentially higher quality embeddings
- Lower client memory usage

**Cons:**
- Requires network connectivity
- Per-query API costs
- Latency for each search
- Privacy concerns with hymn data

**Why Rejected:** Directly conflicts with offline-first requirement.

### Pre-computed Embeddings Only (No Local Model)

**Pros:**
- Faster initial load
- Lower runtime memory
- Consistent embeddings across users

**Cons:**
- Cannot embed new search queries
- Updates require full redownload
- Less flexible search

**Why Rejected:** Search queries must be embedded at runtime for semantic matching.

### Full-Text Search Only (Elasticsearch-like)

**Pros:**
- Simpler implementation
- Lower resource usage
- Fast exact matching

**Cons:**
- No semantic understanding
- Misses thematic connections
- Poor for paraphrased queries

**Why Rejected:** Semantic search is core to the concordance value proposition.

### ONNX Runtime Only (Without Transformers.js)

**Pros:**
- More control over model loading
- Potentially smaller bundle

**Cons:**
- More complex setup
- Less community support
- Harder model conversion

**Why Rejected:** Transformers.js provides better developer experience while using ONNX under the hood.

## Implementation Notes

### Web Worker Architecture

Heavy embedding operations run in a dedicated Web Worker:

```typescript
// Main thread
const embeddingWorker = new Worker('/workers/embedding.js');

embeddingWorker.postMessage({
  type: 'GENERATE_EMBEDDINGS',
  texts: ['hymn text 1', 'hymn text 2', ...]
});

embeddingWorker.onmessage = (event) => {
  if (event.data.type === 'EMBEDDINGS_COMPLETE') {
    const embeddings = event.data.embeddings;
    // Update index
  }
};
```

### IndexedDB Schema for Vectors

```typescript
interface EmbeddingRecord {
  id: string;                    // hymn/verse ID
  type: 'hymn' | 'verse' | 'concordance';
  text: string;                  // Original text
  embedding: Float32Array;       // Vector data
  modelVersion: string;          // For cache invalidation
  createdAt: number;
}

// Store serialized HNSW index
interface IndexRecord {
  id: 'hnsw-index';
  data: ArrayBuffer;             // Serialized index
  config: HNSWConfig;
  version: number;
}
```

### Integration with AgentDB/RuVector

For enhanced performance, the system can optionally leverage AgentDB's HNSW implementation:

```typescript
// Optional AgentDB integration
import { AgentDB } from '@claude-flow/agentdb';

class AgentDBVectorIndex implements VectorIndexPort {
  private db: AgentDB;

  constructor() {
    this.db = new AgentDB({
      hnsw: true,
      dimension: 384,
      metric: 'cosine'
    });
  }

  async search(query: Float32Array, k: number): Promise<VectorSearchResult[]> {
    return this.db.vectorSearch(query, { limit: k });
  }
}
```

## References

- Transformers.js Documentation
- HNSW Algorithm Paper (Malkov & Yashunin, 2018)
- Multilingual Sentence Embeddings (Reimers & Gurevych, 2020)
