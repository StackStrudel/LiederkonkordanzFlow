# ADR-006: Frontend Framework Selection

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application needs a frontend framework that supports:

### Functional Requirements
1. **Offline-First PWA**: Service worker, caching, installability
2. **Complex State Management**: Search state, index status, export progress
3. **Heavy Computation**: Web Worker integration for embeddings/search
4. **Responsive Design**: Desktop and tablet usage
5. **Accessibility**: Screen reader support, keyboard navigation

### Technical Requirements
1. **Performance**: Fast initial load, smooth interactions
2. **Bundle Size**: Minimize initial download
3. **TypeScript Support**: Strong typing throughout
4. **Testing**: Unit and integration test support
5. **Long-Term Maintenance**: Stable, well-supported framework

### Development Requirements
1. **Developer Experience**: Good tooling, hot reload, debugging
2. **Team Familiarity**: Consider learning curve
3. **Ecosystem**: UI components, utilities available
4. **Documentation**: Comprehensive, up-to-date docs

### Integration Requirements
1. **Web Workers**: Easy worker communication
2. **IndexedDB**: Async data layer integration
3. **Service Workers**: PWA support
4. **Claude-Flow**: Potential for AI-assisted features

## Decision

**We will use Svelte 5 with SvelteKit for the frontend framework.**

### Rationale

#### 1. Performance Advantages

Svelte compiles to vanilla JavaScript with no runtime overhead:

```svelte
<!-- Svelte: No virtual DOM, direct DOM manipulation -->
<script lang="ts">
  let searchQuery = $state('');
  let results = $state<SearchResult[]>([]);

  async function handleSearch() {
    results = await searchService.search(searchQuery);
  }
</script>

<input bind:value={searchQuery} on:input={handleSearch} />

{#each results as result}
  <SearchResultCard {result} />
{/each}
```

**Performance comparison for typical hymn search scenario:**

| Metric | React | Vue | Svelte |
|--------|-------|-----|--------|
| Bundle size (min+gz) | ~45KB | ~35KB | ~3KB |
| Time to Interactive | ~1.5s | ~1.3s | ~0.8s |
| Memory usage | Higher | Medium | Lower |
| Update performance | Virtual DOM diff | Virtual DOM diff | Direct DOM |

#### 2. PWA Support with SvelteKit

SvelteKit provides excellent PWA capabilities:

```typescript
// svelte.config.js
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';
import adapter from '@sveltejs/adapter-static';

export default {
  preprocess: vitePreprocess(),
  kit: {
    adapter: adapter({
      fallback: 'index.html',  // SPA fallback for offline
      precompress: true
    }),
    serviceWorker: {
      register: true
    }
  }
};
```

Service worker integration:

```typescript
// src/service-worker.ts
import { build, files, version } from '$service-worker';

const CACHE_NAME = `liederkonkordanz-${version}`;

const ASSETS = [
  ...build,  // Built app files
  ...files   // Static files
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME)
      .then(cache => cache.addAll(ASSETS))
  );
});

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') return;

  event.respondWith(
    caches.match(event.request)
      .then(cached => cached || fetch(event.request))
  );
});
```

#### 3. State Management with Svelte 5 Runes

Svelte 5's runes provide reactive state without external libraries:

```svelte
<script lang="ts">
  // Global state store
  import { searchState } from '$lib/stores/search.svelte';

  // Local reactive state
  let isLoading = $state(false);

  // Derived state
  let hasResults = $derived(searchState.results.length > 0);

  // Effects
  $effect(() => {
    if (searchState.query) {
      performSearch(searchState.query);
    }
  });
</script>
```

State store implementation:

```typescript
// src/lib/stores/search.svelte.ts
import type { SearchResult, AnalyzedQuery } from '$lib/types';

class SearchState {
  query = $state('');
  results = $state<SearchResult[]>([]);
  isSearching = $state(false);
  error = $state<string | null>(null);
  analyzedQuery = $state<AnalyzedQuery | null>(null);

  // Computed
  get hasResults() {
    return this.results.length > 0;
  }

  get resultCount() {
    return this.results.length;
  }

  // Actions
  async search(query: string) {
    this.query = query;
    this.isSearching = true;
    this.error = null;

    try {
      const result = await searchService.search(query);
      this.results = result.results;
      this.analyzedQuery = result.query;
    } catch (e) {
      this.error = e instanceof Error ? e.message : 'Search failed';
    } finally {
      this.isSearching = false;
    }
  }

  clear() {
    this.query = '';
    this.results = [];
    this.analyzedQuery = null;
  }
}

export const searchState = new SearchState();
```

#### 4. Web Worker Integration

Svelte works seamlessly with Web Workers:

```typescript
// src/lib/workers/embedding.worker.ts
import { pipeline } from '@xenova/transformers';

let embeddingPipeline: any = null;

self.onmessage = async (event) => {
  const { type, payload } = event.data;

  switch (type) {
    case 'INIT':
      embeddingPipeline = await pipeline(
        'feature-extraction',
        'Xenova/multilingual-e5-small'
      );
      self.postMessage({ type: 'READY' });
      break;

    case 'EMBED':
      const embeddings = await embeddingPipeline(payload.texts, {
        pooling: 'mean',
        normalize: true
      });
      self.postMessage({
        type: 'EMBEDDINGS',
        payload: embeddings.tolist()
      });
      break;
  }
};
```

Svelte component using the worker:

```svelte
<script lang="ts">
  import { onMount } from 'svelte';
  import { EmbeddingWorker } from '$lib/workers';

  let worker: Worker;
  let isReady = $state(false);
  let progress = $state(0);

  onMount(() => {
    worker = new Worker(
      new URL('$lib/workers/embedding.worker.ts', import.meta.url),
      { type: 'module' }
    );

    worker.onmessage = (event) => {
      const { type, payload } = event.data;

      if (type === 'READY') {
        isReady = true;
      } else if (type === 'PROGRESS') {
        progress = payload.percent;
      }
    };

    worker.postMessage({ type: 'INIT' });

    return () => worker.terminate();
  });
</script>

{#if !isReady}
  <LoadingIndicator {progress} />
{:else}
  <SearchInterface />
{/if}
```

#### 5. Component Architecture

```
src/
  lib/
    components/
      search/
        SearchBox.svelte
        SearchResults.svelte
        SearchResultCard.svelte
        SearchFilters.svelte
      hymn/
        HymnDisplay.svelte
        HymnStanza.svelte
        HymnMetadata.svelte
      bible/
        BibleNavigator.svelte
        VerseDisplay.svelte
      export/
        ExportDialog.svelte
        ExportProgress.svelte
        FormatSelector.svelte
      common/
        Button.svelte
        Input.svelte
        Modal.svelte
        Toast.svelte
    stores/
      search.svelte.ts
      index.svelte.ts
      preferences.svelte.ts
    services/
      searchService.ts
      embeddingService.ts
      storageService.ts
      exportService.ts
    workers/
      embedding.worker.ts
      xmlParser.worker.ts
      export.worker.ts
    types/
      index.ts
  routes/
    +layout.svelte
    +page.svelte
    search/
      +page.svelte
    browse/
      +page.svelte
    export/
      +page.svelte
    settings/
      +page.svelte
```

#### 6. Accessibility Implementation

```svelte
<!-- SearchBox.svelte -->
<script lang="ts">
  import { searchState } from '$lib/stores/search.svelte';

  let inputRef: HTMLInputElement;

  function handleKeydown(event: KeyboardEvent) {
    if (event.key === 'Escape') {
      searchState.clear();
      inputRef.blur();
    }
  }
</script>

<div class="search-container" role="search">
  <label for="search-input" class="visually-hidden">
    Suche nach Liedern oder Bibelstellen
  </label>

  <input
    bind:this={inputRef}
    id="search-input"
    type="search"
    bind:value={searchState.query}
    on:keydown={handleKeydown}
    placeholder="Stichwort, Bibelstelle oder Liedtitel..."
    aria-describedby="search-help"
    aria-busy={searchState.isSearching}
    aria-controls="search-results"
  />

  <p id="search-help" class="visually-hidden">
    Geben Sie ein Stichwort, eine Bibelstelle (z.B. Joh 3,16) oder einen Liedtitel ein.
  </p>

  {#if searchState.isSearching}
    <span class="loading-indicator" aria-live="polite">
      Suche...
    </span>
  {/if}
</div>

<div
  id="search-results"
  role="region"
  aria-label="Suchergebnisse"
  aria-live="polite"
>
  {#if searchState.hasResults}
    <p class="results-count">
      {searchState.resultCount} Ergebnisse gefunden
    </p>

    <ul class="results-list">
      {#each searchState.results as result}
        <li>
          <SearchResultCard {result} />
        </li>
      {/each}
    </ul>
  {:else if searchState.query && !searchState.isSearching}
    <p>Keine Ergebnisse fuer "{searchState.query}"</p>
  {/if}
</div>

<style>
  .visually-hidden {
    position: absolute;
    width: 1px;
    height: 1px;
    padding: 0;
    margin: -1px;
    overflow: hidden;
    clip: rect(0, 0, 0, 0);
    border: 0;
  }
</style>
```

#### 7. Testing Setup

```typescript
// vitest.config.ts
import { defineConfig } from 'vitest/config';
import { svelte } from '@sveltejs/vite-plugin-svelte';

export default defineConfig({
  plugins: [svelte({ hot: !process.env.VITEST })],
  test: {
    include: ['src/**/*.{test,spec}.{js,ts}'],
    environment: 'jsdom',
    globals: true,
    setupFiles: ['./src/tests/setup.ts']
  }
});
```

Component test example:

```typescript
// SearchBox.test.ts
import { render, fireEvent, waitFor } from '@testing-library/svelte';
import { describe, it, expect, vi } from 'vitest';
import SearchBox from './SearchBox.svelte';
import { searchState } from '$lib/stores/search.svelte';

describe('SearchBox', () => {
  it('updates search state on input', async () => {
    const { getByRole } = render(SearchBox);
    const input = getByRole('searchbox');

    await fireEvent.input(input, { target: { value: 'Auferstehung' } });

    expect(searchState.query).toBe('Auferstehung');
  });

  it('shows loading state during search', async () => {
    const { getByText } = render(SearchBox);

    searchState.isSearching = true;

    await waitFor(() => {
      expect(getByText('Suche...')).toBeInTheDocument();
    });
  });

  it('clears search on Escape', async () => {
    const { getByRole } = render(SearchBox);
    const input = getByRole('searchbox');

    searchState.query = 'test';
    await fireEvent.keyDown(input, { key: 'Escape' });

    expect(searchState.query).toBe('');
  });
});
```

## Consequences

### Positive

1. **Excellent Performance**: Compiled output, no runtime overhead
2. **Small Bundle**: ~3KB framework vs ~45KB for React
3. **Simple Mental Model**: No virtual DOM, reactive by default
4. **Great DX**: Less boilerplate, intuitive syntax
5. **Built-in PWA**: SvelteKit's service worker support
6. **TypeScript First**: Excellent TS integration

### Negative

1. **Smaller Ecosystem**: Fewer ready-made components than React
2. **Team Learning**: May require learning new patterns
3. **Tooling Maturity**: Some tools less mature than React equivalents
4. **Hiring Pool**: Fewer Svelte developers than React

### Mitigations

- Build custom component library for project needs
- Invest in team training
- Contribute to ecosystem where gaps exist
- Document patterns for team consistency

## Alternatives Considered

### React with Next.js

**Pros:**
- Largest ecosystem
- Most common skill set
- Excellent tooling
- Strong community support

**Cons:**
- Larger bundle size
- Virtual DOM overhead
- More boilerplate
- Hooks complexity

**Why Rejected:** Performance overhead matters for offline-first app with heavy client-side processing.

### Vue 3 with Nuxt 3

**Pros:**
- Good balance of size and features
- Composition API is clean
- Strong ecosystem
- Good TypeScript support

**Cons:**
- Larger than Svelte
- Virtual DOM (though optimized)
- Less radical performance gains

**Why Rejected:** Svelte's compiled approach better suits our performance needs.

### Solid.js

**Pros:**
- React-like but truly reactive
- Excellent performance
- No virtual DOM
- Fine-grained reactivity

**Cons:**
- Smaller ecosystem than Svelte
- Fewer meta-frameworks
- Less mature tooling

**Why Rejected:** SvelteKit provides better full-stack capabilities.

### Vanilla JS + Web Components

**Pros:**
- No framework overhead
- Browser-native
- Maximum flexibility
- Future-proof

**Cons:**
- More manual work
- No reactive primitives
- State management complexity
- Testing complexity

**Why Rejected:** Development velocity would suffer significantly.

## Implementation Notes

### Project Setup

```bash
# Create SvelteKit project
npx sv create liederkonkordanz
cd liederkonkordanz

# Install dependencies
npm install

# Add TypeScript strict mode
# tsconfig.json: "strict": true

# Add PWA support
npm install -D @vite-pwa/sveltekit

# Add testing
npm install -D vitest @testing-library/svelte jsdom

# Add UI utilities
npm install tailwindcss @tailwindcss/typography
```

### Performance Budget

| Asset | Budget | Actual Target |
|-------|--------|---------------|
| Initial JS | <50KB | ~30KB |
| Initial CSS | <20KB | ~15KB |
| Total Initial | <100KB | ~60KB |
| LCP | <2.5s | <1.5s |
| FID | <100ms | <50ms |
| CLS | <0.1 | <0.05 |

### Recommended Extensions

- `svelte.svelte-vscode` - Official VS Code extension
- Prettier with `prettier-plugin-svelte`
- ESLint with `eslint-plugin-svelte`

## References

- Svelte 5 Documentation (runes)
- SvelteKit Documentation
- "Rethinking Reactivity" - Rich Harris
- Web.dev PWA Guidelines
