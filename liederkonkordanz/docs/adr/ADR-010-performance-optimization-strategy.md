# ADR-010: Performance Optimization Strategy

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application must deliver excellent performance despite running entirely client-side with significant computational requirements:

### Performance Challenges

1. **Initial Load**: Download and parse XML data, load embedding model (~100-200MB total)
2. **Index Building**: Generate embeddings for ~2,000 hymns and build HNSW index
3. **Search Latency**: Hybrid BM25 + vector search must feel instantaneous
4. **Export Generation**: Large concordance exports (50,000+ rows)
5. **Memory Constraints**: Browser tab memory limits
6. **Mobile Devices**: Limited CPU and memory

### Performance Requirements

| Metric | Target | Critical Threshold |
|--------|--------|-------------------|
| First Contentful Paint (FCP) | <1.5s | <2.5s |
| Largest Contentful Paint (LCP) | <2.0s | <2.5s |
| First Input Delay (FID) | <50ms | <100ms |
| Cumulative Layout Shift (CLS) | <0.05 | <0.1 |
| Time to Interactive (TTI) | <3.0s | <5.0s |
| Search Response Time | <100ms | <200ms |
| Export Generation (10k rows) | <5s | <10s |
| Memory Usage (peak) | <300MB | <500MB |

### Browser Support Matrix

| Browser | Min Version | Notes |
|---------|-------------|-------|
| Chrome | 90+ | Primary target |
| Firefox | 90+ | Full support |
| Safari | 15+ | WASM considerations |
| Edge | 90+ | Chromium-based |
| Mobile Chrome | 90+ | Memory constraints |
| Mobile Safari | 15+ | Strictest memory limits |

## Decision

**We will implement a comprehensive performance optimization strategy focusing on progressive loading, Web Worker offloading, efficient data structures, and aggressive caching.**

### Optimization Architecture

```
+------------------------------------------------------------------------+
|                      Performance Optimization Layers                     |
+------------------------------------------------------------------------+
|                                                                          |
|  Layer 1: Loading Optimization                                           |
|  ┌────────────────────────────────────────────────────────────────────┐  |
|  │ - Code splitting (route-based)                                      │  |
|  │ - Lazy loading of heavy components                                  │  |
|  │ - Preload critical resources                                        │  |
|  │ - Service worker prefetching                                        │  |
|  └────────────────────────────────────────────────────────────────────┘  |
|                                                                          |
|  Layer 2: Runtime Optimization                                           |
|  ┌────────────────────────────────────────────────────────────────────┐  |
|  │ - Web Worker for embeddings/search                                  │  |
|  │ - Request animation frame for UI updates                            │  |
|  │ - Virtual scrolling for large lists                                 │  |
|  │ - Debounced/throttled inputs                                        │  |
|  └────────────────────────────────────────────────────────────────────┘  |
|                                                                          |
|  Layer 3: Data Structure Optimization                                    |
|  ┌────────────────────────────────────────────────────────────────────┐  |
|  │ - HNSW for O(log n) vector search                                   │  |
|  │ - Inverted index for BM25                                           │  |
|  │ - Compact binary storage for embeddings                             │  |
|  │ - LRU cache for frequent queries                                    │  |
|  └────────────────────────────────────────────────────────────────────┘  |
|                                                                          |
|  Layer 4: Caching Strategy                                               |
|  ┌────────────────────────────────────────────────────────────────────┐  |
|  │ - IndexedDB for persistent data                                     │  |
|  │ - Memory cache for hot data                                         │  |
|  │ - Service worker cache for assets                                   │  |
|  │ - Search result cache                                               │  |
|  └────────────────────────────────────────────────────────────────────┘  |
|                                                                          |
+------------------------------------------------------------------------+
```

### Component Optimizations

#### 1. Code Splitting and Lazy Loading

```typescript
// vite.config.ts
import { sveltekit } from '@sveltejs/kit/vite';
import { defineConfig } from 'vite';

export default defineConfig({
  plugins: [sveltekit()],
  build: {
    rollupOptions: {
      output: {
        manualChunks: {
          // Core framework
          'svelte': ['svelte'],

          // Heavy libraries - lazy loaded
          'transformers': ['@xenova/transformers'],
          'xlsx': ['xlsx'],
          'jspdf': ['jspdf', 'jspdf-autotable'],

          // Search engine
          'search': [
            './src/lib/search/bm25.ts',
            './src/lib/search/hnsw.ts',
            './src/lib/search/hybrid.ts'
          ]
        }
      }
    },
    target: 'esnext',
    minify: 'terser',
    terserOptions: {
      compress: {
        drop_console: true,
        drop_debugger: true
      }
    }
  }
});
```

```svelte
<!-- Lazy load export dialog -->
<script lang="ts">
  import { onMount } from 'svelte';

  let ExportDialog: typeof import('$lib/components/export/ExportDialog.svelte').default;
  let showExport = $state(false);

  async function openExport() {
    if (!ExportDialog) {
      const module = await import('$lib/components/export/ExportDialog.svelte');
      ExportDialog = module.default;
    }
    showExport = true;
  }
</script>

<button onclick={openExport}>Export</button>

{#if showExport && ExportDialog}
  <svelte:component this={ExportDialog} onclose={() => showExport = false} />
{/if}
```

#### 2. Web Worker Architecture

```typescript
// src/lib/workers/searchWorker.ts
import { BM25Index } from '../search/bm25';
import { HNSWIndex } from '../search/hnsw';
import { ScoreFusion } from '../search/fusion';

let bm25Index: BM25Index | null = null;
let hnswIndex: HNSWIndex | null = null;
let embeddingModel: any = null;

self.onmessage = async (event) => {
  const { type, payload, id } = event.data;

  try {
    let result;

    switch (type) {
      case 'INIT_INDICES':
        await initializeIndices(payload);
        result = { status: 'ready' };
        break;

      case 'SEARCH':
        result = await performSearch(payload);
        break;

      case 'BUILD_INDEX':
        result = await buildIndex(payload);
        break;

      case 'GENERATE_EMBEDDINGS':
        result = await generateEmbeddings(payload);
        break;
    }

    self.postMessage({ type: 'SUCCESS', id, result });
  } catch (error) {
    self.postMessage({
      type: 'ERROR',
      id,
      error: error instanceof Error ? error.message : 'Unknown error'
    });
  }
};

async function initializeIndices(data: {
  hymns: any[];
  embeddings: ArrayBuffer;
  hnswData: ArrayBuffer;
}): Promise<void> {
  // Initialize BM25
  bm25Index = new BM25Index(data.hymns);

  // Load HNSW from serialized data
  hnswIndex = await HNSWIndex.deserialize(data.hnswData);

  // Load embeddings into memory
  const embeddingsArray = new Float32Array(data.embeddings);
  hnswIndex.loadEmbeddings(embeddingsArray);
}

async function performSearch(query: {
  text: string;
  limit: number;
  threshold: number;
}): Promise<any[]> {
  const startTime = performance.now();

  // Generate query embedding
  const queryEmbedding = await embeddingModel.encode(query.text);

  // Parallel search
  const [bm25Results, hnswResults] = await Promise.all([
    bm25Index!.search(query.text.split(' '), query.limit),
    hnswIndex!.search(queryEmbedding, query.limit)
  ]);

  // Fuse results
  const fused = ScoreFusion.reciprocalRankFusion(
    bm25Results,
    hnswResults,
    { k: 60, lexicalWeight: 0.4, semanticWeight: 0.4 }
  );

  const endTime = performance.now();

  return {
    results: fused.slice(0, query.limit),
    timing: {
      total: endTime - startTime,
      bm25: bm25Results.timing,
      hnsw: hnswResults.timing
    }
  };
}

async function generateEmbeddings(payload: {
  texts: string[];
  batchSize: number;
  onProgress?: boolean;
}): Promise<Float32Array[]> {
  const { texts, batchSize = 32, onProgress } = payload;
  const embeddings: Float32Array[] = [];

  for (let i = 0; i < texts.length; i += batchSize) {
    const batch = texts.slice(i, i + batchSize);
    const batchEmbeddings = await embeddingModel.encode(batch, {
      pooling: 'mean',
      normalize: true
    });

    embeddings.push(...batchEmbeddings);

    if (onProgress) {
      self.postMessage({
        type: 'PROGRESS',
        progress: (i + batch.length) / texts.length
      });
    }

    // Yield to prevent blocking
    await new Promise(resolve => setTimeout(resolve, 0));
  }

  return embeddings;
}
```

```typescript
// src/lib/services/workerPool.ts
class WorkerPool {
  private workers: Worker[] = [];
  private queue: Array<{
    message: any;
    resolve: (value: any) => void;
    reject: (error: Error) => void;
  }> = [];
  private busy: Set<Worker> = new Set();

  constructor(
    private workerScript: string,
    private poolSize: number = navigator.hardwareConcurrency || 4
  ) {
    this.initialize();
  }

  private initialize(): void {
    for (let i = 0; i < this.poolSize; i++) {
      const worker = new Worker(
        new URL(this.workerScript, import.meta.url),
        { type: 'module' }
      );

      worker.onmessage = (event) => this.handleMessage(worker, event);
      worker.onerror = (error) => this.handleError(worker, error);

      this.workers.push(worker);
    }
  }

  async execute<T>(message: any): Promise<T> {
    return new Promise((resolve, reject) => {
      const task = { message, resolve, reject };

      const availableWorker = this.workers.find(w => !this.busy.has(w));

      if (availableWorker) {
        this.runTask(availableWorker, task);
      } else {
        this.queue.push(task);
      }
    });
  }

  private runTask(worker: Worker, task: typeof this.queue[0]): void {
    this.busy.add(worker);
    (worker as any).__currentTask = task;
    worker.postMessage(task.message);
  }

  private handleMessage(worker: Worker, event: MessageEvent): void {
    const task = (worker as any).__currentTask;

    if (event.data.type === 'SUCCESS') {
      task.resolve(event.data.result);
    } else if (event.data.type === 'ERROR') {
      task.reject(new Error(event.data.error));
    }

    this.busy.delete(worker);

    // Process next task in queue
    if (this.queue.length > 0) {
      const nextTask = this.queue.shift()!;
      this.runTask(worker, nextTask);
    }
  }

  private handleError(worker: Worker, error: ErrorEvent): void {
    const task = (worker as any).__currentTask;
    task?.reject(new Error(error.message));
    this.busy.delete(worker);
  }

  terminate(): void {
    this.workers.forEach(w => w.terminate());
    this.workers = [];
    this.queue = [];
    this.busy.clear();
  }
}

export const searchWorkerPool = new WorkerPool('./searchWorker.ts', 2);
export const exportWorkerPool = new WorkerPool('./exportWorker.ts', 1);
```

#### 3. Virtual Scrolling for Large Lists

```svelte
<!-- src/lib/components/common/VirtualList.svelte -->
<script lang="ts" generics="T">
  import { onMount } from 'svelte';

  interface Props {
    items: T[];
    itemHeight: number;
    visibleCount?: number;
    buffer?: number;
    class?: string;
  }

  let {
    items,
    itemHeight,
    visibleCount = 20,
    buffer = 5,
    class: className = ''
  }: Props = $props();

  let scrollTop = $state(0);
  let containerRef: HTMLDivElement;

  // Calculate visible range
  let startIndex = $derived(Math.max(0, Math.floor(scrollTop / itemHeight) - buffer));
  let endIndex = $derived(Math.min(items.length, startIndex + visibleCount + buffer * 2));
  let visibleItems = $derived(items.slice(startIndex, endIndex));

  // Total height for scroll
  let totalHeight = $derived(items.length * itemHeight);

  // Offset for visible items
  let offsetY = $derived(startIndex * itemHeight);

  function handleScroll(event: Event) {
    scrollTop = (event.target as HTMLDivElement).scrollTop;
  }
</script>

<div
  bind:this={containerRef}
  class="virtual-list-container {className}"
  onscroll={handleScroll}
  style="height: {visibleCount * itemHeight}px; overflow-y: auto;"
>
  <div
    class="virtual-list-spacer"
    style="height: {totalHeight}px; position: relative;"
  >
    <div
      class="virtual-list-items"
      style="transform: translateY({offsetY}px);"
    >
      {#each visibleItems as item, index (startIndex + index)}
        <div
          class="virtual-list-item"
          style="height: {itemHeight}px;"
        >
          <slot {item} index={startIndex + index} />
        </div>
      {/each}
    </div>
  </div>
</div>

<style>
  .virtual-list-container {
    contain: strict;
    will-change: scroll-position;
  }

  .virtual-list-items {
    position: absolute;
    top: 0;
    left: 0;
    right: 0;
  }
</style>
```

#### 4. Search Optimization with Caching

```typescript
// src/lib/services/searchCache.ts
interface CacheEntry<T> {
  value: T;
  timestamp: number;
  hits: number;
}

class LRUCache<K, V> {
  private cache: Map<K, CacheEntry<V>> = new Map();
  private maxSize: number;
  private maxAge: number;

  constructor(maxSize: number = 100, maxAge: number = 5 * 60 * 1000) {
    this.maxSize = maxSize;
    this.maxAge = maxAge;
  }

  get(key: K): V | undefined {
    const entry = this.cache.get(key);

    if (!entry) return undefined;

    // Check expiration
    if (Date.now() - entry.timestamp > this.maxAge) {
      this.cache.delete(key);
      return undefined;
    }

    // Update hit count and move to end (most recently used)
    entry.hits++;
    this.cache.delete(key);
    this.cache.set(key, entry);

    return entry.value;
  }

  set(key: K, value: V): void {
    // Evict if at capacity
    if (this.cache.size >= this.maxSize) {
      const oldestKey = this.cache.keys().next().value;
      this.cache.delete(oldestKey);
    }

    this.cache.set(key, {
      value,
      timestamp: Date.now(),
      hits: 0
    });
  }

  has(key: K): boolean {
    return this.get(key) !== undefined;
  }

  clear(): void {
    this.cache.clear();
  }

  getStats(): { size: number; hitRate: number } {
    let totalHits = 0;
    let totalAccesses = 0;

    for (const entry of this.cache.values()) {
      totalHits += entry.hits;
      totalAccesses += entry.hits + 1;
    }

    return {
      size: this.cache.size,
      hitRate: totalAccesses > 0 ? totalHits / totalAccesses : 0
    };
  }
}

// Specialized search cache
class SearchCache {
  private queryCache: LRUCache<string, any>;
  private embeddingCache: LRUCache<string, Float32Array>;

  constructor() {
    this.queryCache = new LRUCache(100, 10 * 60 * 1000);  // 10 min
    this.embeddingCache = new LRUCache(50, 30 * 60 * 1000);  // 30 min
  }

  getCachedResults(query: string): any | undefined {
    const normalized = this.normalizeQuery(query);
    return this.queryCache.get(normalized);
  }

  cacheResults(query: string, results: any): void {
    const normalized = this.normalizeQuery(query);
    this.queryCache.set(normalized, results);
  }

  getCachedEmbedding(text: string): Float32Array | undefined {
    return this.embeddingCache.get(text);
  }

  cacheEmbedding(text: string, embedding: Float32Array): void {
    this.embeddingCache.set(text, embedding);
  }

  private normalizeQuery(query: string): string {
    return query.toLowerCase().trim();
  }

  getStats(): { queryCache: any; embeddingCache: any } {
    return {
      queryCache: this.queryCache.getStats(),
      embeddingCache: this.embeddingCache.getStats()
    };
  }
}

export const searchCache = new SearchCache();
```

#### 5. Debounced Search Input

```svelte
<!-- src/lib/components/search/SearchBox.svelte -->
<script lang="ts">
  import { searchState } from '$lib/stores/search.svelte';

  let inputValue = $state('');
  let debounceTimer: ReturnType<typeof setTimeout>;
  const DEBOUNCE_MS = 150;

  function handleInput(event: Event) {
    const value = (event.target as HTMLInputElement).value;
    inputValue = value;

    // Clear existing timer
    clearTimeout(debounceTimer);

    // Immediate feedback for empty input
    if (!value.trim()) {
      searchState.clear();
      return;
    }

    // Debounce actual search
    debounceTimer = setTimeout(() => {
      searchState.search(value);
    }, DEBOUNCE_MS);
  }

  // Immediate search on Enter
  function handleKeydown(event: KeyboardEvent) {
    if (event.key === 'Enter') {
      clearTimeout(debounceTimer);
      searchState.search(inputValue);
    }
  }
</script>

<input
  type="search"
  value={inputValue}
  oninput={handleInput}
  onkeydown={handleKeydown}
  placeholder="Suchen..."
/>
```

#### 6. Progressive Index Building

```typescript
// src/lib/services/indexBuilder.ts
interface BuildProgress {
  phase: 'parsing' | 'embedding' | 'indexing' | 'complete';
  current: number;
  total: number;
  message: string;
}

class ProgressiveIndexBuilder {
  private abortController: AbortController | null = null;

  async buildIndex(
    onProgress: (progress: BuildProgress) => void
  ): Promise<void> {
    this.abortController = new AbortController();
    const signal = this.abortController.signal;

    try {
      // Phase 1: Parse XML data
      onProgress({ phase: 'parsing', current: 0, total: 3, message: 'Lade Liedtexte...' });
      const hymns = await this.parseHymns(signal);

      onProgress({ phase: 'parsing', current: 1, total: 3, message: 'Lade Bibeltexte...' });
      const verses = await this.parseVerses(signal);

      onProgress({ phase: 'parsing', current: 2, total: 3, message: 'Lade Konkordanz...' });
      const concordance = await this.parseConcordance(signal);

      // Phase 2: Generate embeddings (in batches)
      const totalTexts = hymns.length + verses.length;
      let processed = 0;

      const embeddings = new Map<string, Float32Array>();

      // Process hymns in batches
      for (let i = 0; i < hymns.length; i += 32) {
        if (signal.aborted) throw new Error('Aborted');

        const batch = hymns.slice(i, i + 32);
        const batchEmbeddings = await this.generateEmbeddings(
          batch.map(h => h.text),
          signal
        );

        batch.forEach((hymn, idx) => {
          embeddings.set(hymn.id, batchEmbeddings[idx]);
        });

        processed += batch.length;
        onProgress({
          phase: 'embedding',
          current: processed,
          total: totalTexts,
          message: `Verarbeite Lied ${processed} von ${hymns.length}...`
        });

        // Yield to UI
        await this.yieldToUI();
      }

      // Phase 3: Build HNSW index
      onProgress({ phase: 'indexing', current: 0, total: 1, message: 'Erstelle Suchindex...' });

      const hnswIndex = await this.buildHNSWIndex(embeddings, signal);

      // Store results
      await this.persistIndex(hymns, embeddings, hnswIndex);

      onProgress({ phase: 'complete', current: 1, total: 1, message: 'Fertig!' });

    } catch (error) {
      if (error instanceof Error && error.message === 'Aborted') {
        console.log('Index building aborted');
      } else {
        throw error;
      }
    }
  }

  abort(): void {
    this.abortController?.abort();
  }

  private async yieldToUI(): Promise<void> {
    return new Promise(resolve => {
      requestAnimationFrame(() => {
        setTimeout(resolve, 0);
      });
    });
  }

  private async generateEmbeddings(
    texts: string[],
    signal: AbortSignal
  ): Promise<Float32Array[]> {
    // Use worker pool for actual embedding generation
    return searchWorkerPool.execute({
      type: 'GENERATE_EMBEDDINGS',
      payload: { texts, batchSize: 32 }
    });
  }

  private async buildHNSWIndex(
    embeddings: Map<string, Float32Array>,
    signal: AbortSignal
  ): Promise<any> {
    // Build HNSW in worker
    const embeddingArray = new Float32Array(embeddings.size * 384);
    const ids: string[] = [];

    let offset = 0;
    for (const [id, embedding] of embeddings) {
      ids.push(id);
      embeddingArray.set(embedding, offset);
      offset += embedding.length;
    }

    return searchWorkerPool.execute({
      type: 'BUILD_INDEX',
      payload: { embeddings: embeddingArray.buffer, ids }
    });
  }

  private async parseHymns(signal: AbortSignal): Promise<any[]> {
    // Implementation
    return [];
  }

  private async parseVerses(signal: AbortSignal): Promise<any[]> {
    // Implementation
    return [];
  }

  private async parseConcordance(signal: AbortSignal): Promise<any[]> {
    // Implementation
    return [];
  }

  private async persistIndex(
    hymns: any[],
    embeddings: Map<string, Float32Array>,
    hnswIndex: any
  ): Promise<void> {
    // Store in IndexedDB
  }
}

export const indexBuilder = new ProgressiveIndexBuilder();
```

#### 7. Memory Management

```typescript
// src/lib/services/memoryManager.ts
interface MemoryStats {
  usedJSHeapSize: number;
  totalJSHeapSize: number;
  jsHeapSizeLimit: number;
  percentUsed: number;
}

class MemoryManager {
  private readonly MEMORY_THRESHOLD = 0.7;  // 70% of limit
  private readonly CHECK_INTERVAL = 30000;  // 30 seconds

  private intervalId: ReturnType<typeof setInterval> | null = null;
  private onPressure: (() => void)[] = [];

  start(): void {
    if ('memory' in performance) {
      this.intervalId = setInterval(() => {
        this.checkMemory();
      }, this.CHECK_INTERVAL);
    }
  }

  stop(): void {
    if (this.intervalId) {
      clearInterval(this.intervalId);
      this.intervalId = null;
    }
  }

  getStats(): MemoryStats | null {
    if (!('memory' in performance)) {
      return null;
    }

    const memory = (performance as any).memory;

    return {
      usedJSHeapSize: memory.usedJSHeapSize,
      totalJSHeapSize: memory.totalJSHeapSize,
      jsHeapSizeLimit: memory.jsHeapSizeLimit,
      percentUsed: memory.usedJSHeapSize / memory.jsHeapSizeLimit
    };
  }

  onMemoryPressure(callback: () => void): () => void {
    this.onPressure.push(callback);
    return () => {
      this.onPressure = this.onPressure.filter(cb => cb !== callback);
    };
  }

  private checkMemory(): void {
    const stats = this.getStats();

    if (stats && stats.percentUsed > this.MEMORY_THRESHOLD) {
      console.warn(`Memory pressure: ${(stats.percentUsed * 100).toFixed(1)}% used`);

      // Notify listeners
      for (const callback of this.onPressure) {
        try {
          callback();
        } catch (error) {
          console.error('Memory pressure callback error:', error);
        }
      }

      // Trigger garbage collection hint
      this.suggestGC();
    }
  }

  private suggestGC(): void {
    // Clear caches
    searchCache.clear();

    // Release any large objects that can be recreated
    if (typeof gc === 'function') {
      gc();  // Only available with --expose-gc flag
    }
  }

  // Estimate size of an object in bytes
  estimateSize(obj: unknown): number {
    const seen = new WeakSet();

    function sizeOf(value: unknown): number {
      if (value === null || value === undefined) return 0;

      switch (typeof value) {
        case 'boolean':
          return 4;
        case 'number':
          return 8;
        case 'string':
          return (value as string).length * 2;
        case 'object':
          if (seen.has(value as object)) return 0;
          seen.add(value as object);

          if (value instanceof ArrayBuffer) {
            return value.byteLength;
          }

          if (ArrayBuffer.isView(value)) {
            return (value as ArrayBufferView).byteLength;
          }

          if (Array.isArray(value)) {
            return value.reduce((sum, item) => sum + sizeOf(item), 0);
          }

          if (value instanceof Map) {
            let size = 0;
            for (const [k, v] of value) {
              size += sizeOf(k) + sizeOf(v);
            }
            return size;
          }

          if (value instanceof Set) {
            let size = 0;
            for (const item of value) {
              size += sizeOf(item);
            }
            return size;
          }

          // Plain object
          return Object.entries(value as object).reduce(
            (sum, [key, val]) => sum + sizeOf(key) + sizeOf(val),
            0
          );

        default:
          return 0;
      }
    }

    return sizeOf(obj);
  }
}

export const memoryManager = new MemoryManager();
```

### Performance Monitoring

```typescript
// src/lib/services/performanceMonitor.ts
interface PerformanceMetrics {
  searchLatency: number[];
  renderTime: number[];
  memoryUsage: number[];
  cacheHitRate: number;
}

class PerformanceMonitor {
  private metrics: PerformanceMetrics = {
    searchLatency: [],
    renderTime: [],
    memoryUsage: [],
    cacheHitRate: 0
  };

  private readonly MAX_SAMPLES = 100;

  recordSearchLatency(ms: number): void {
    this.addSample('searchLatency', ms);
  }

  recordRenderTime(ms: number): void {
    this.addSample('renderTime', ms);
  }

  recordMemoryUsage(): void {
    const stats = memoryManager.getStats();
    if (stats) {
      this.addSample('memoryUsage', stats.percentUsed * 100);
    }
  }

  updateCacheHitRate(rate: number): void {
    this.metrics.cacheHitRate = rate;
  }

  private addSample(metric: keyof Omit<PerformanceMetrics, 'cacheHitRate'>, value: number): void {
    const samples = this.metrics[metric];
    samples.push(value);

    if (samples.length > this.MAX_SAMPLES) {
      samples.shift();
    }
  }

  getAverages(): {
    avgSearchLatency: number;
    avgRenderTime: number;
    avgMemoryUsage: number;
    cacheHitRate: number;
  } {
    const average = (arr: number[]) =>
      arr.length > 0 ? arr.reduce((a, b) => a + b, 0) / arr.length : 0;

    return {
      avgSearchLatency: average(this.metrics.searchLatency),
      avgRenderTime: average(this.metrics.renderTime),
      avgMemoryUsage: average(this.metrics.memoryUsage),
      cacheHitRate: this.metrics.cacheHitRate
    };
  }

  getP95SearchLatency(): number {
    const sorted = [...this.metrics.searchLatency].sort((a, b) => a - b);
    const index = Math.floor(sorted.length * 0.95);
    return sorted[index] || 0;
  }

  // Send to analytics (if enabled)
  reportMetrics(): void {
    const averages = this.getAverages();
    const p95Search = this.getP95SearchLatency();

    console.log('Performance Metrics:', {
      ...averages,
      p95SearchLatency: p95Search
    });

    // Could send to analytics service if user consents
  }
}

export const performanceMonitor = new PerformanceMonitor();
```

## Consequences

### Positive

1. **Fast Search**: <100ms with caching, HNSW, and parallel execution
2. **Responsive UI**: Web Workers prevent main thread blocking
3. **Low Memory**: Efficient data structures and memory management
4. **Progressive Loading**: User can start searching before full index
5. **Mobile-Friendly**: Optimization for constrained devices

### Negative

1. **Complexity**: More code for optimization
2. **Debugging**: Web Workers harder to debug
3. **Build Time**: Code splitting increases build complexity
4. **Testing**: Performance tests require real-world conditions

### Mitigations

- Use performance monitoring to validate optimizations
- Develop debugging tools for workers
- Automate bundle analysis in CI
- Run performance tests on real devices

## Performance Budget

```typescript
// build-performance-budget.ts
export const PERFORMANCE_BUDGET = {
  // Bundle sizes (gzipped)
  bundles: {
    initial: 50 * 1024,      // 50KB
    app: 100 * 1024,         // 100KB
    transformers: 150 * 1024 // 150KB (lazy)
  },

  // Core Web Vitals
  metrics: {
    FCP: 1500,  // ms
    LCP: 2000,  // ms
    FID: 50,    // ms
    CLS: 0.05,
    TTI: 3000   // ms
  },

  // Application-specific
  app: {
    searchLatency: 100,     // ms
    indexBuildTime: 30000,  // ms (30s)
    exportTime10k: 5000     // ms
  }
};
```

## References

- Web.dev Performance Guidelines
- Core Web Vitals Documentation
- HNSW Algorithm Paper (Malkov & Yashunin)
- Chrome DevTools Performance Analysis
- SvelteKit Performance Best Practices
