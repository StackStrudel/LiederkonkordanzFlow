# Architecture Decision Records - LiederKonkordanz

This directory contains the Architecture Decision Records (ADRs) for the LiederKonkordanz project, a German hymn concordance tool with semantic search capabilities.

## Decision Summary

| ADR | Title | Decision | Status |
|-----|-------|----------|--------|
| [001](./ADR-001-overall-architecture-pattern.md) | Overall Architecture Pattern | Clean Architecture with Offline-First Adaptations | Accepted |
| [002](./ADR-002-embedding-vector-search-strategy.md) | Embedding and Vector Search | Hybrid Local-First with Transformers.js + HNSW | Accepted |
| [003](./ADR-003-data-persistence-strategy.md) | Data Persistence Strategy | Multi-Tier: IndexedDB + Cache API + localStorage | Accepted |
| [004](./ADR-004-search-algorithm-design.md) | Search Algorithm Design | Hybrid BM25 + Semantic with Reciprocal Rank Fusion | Accepted |
| [005](./ADR-005-export-system-architecture.md) | Export System Architecture | Streaming Export with Pluggable Formatters | Accepted |
| [006](./ADR-006-frontend-framework-selection.md) | Frontend Framework Selection | Svelte 5 with SvelteKit | Accepted |

## Key Architectural Principles

### 1. Offline-First
All functionality must work without network connectivity. This drives decisions across storage, embedding, and search strategies.

### 2. Client-Side Processing
All computation (embedding generation, vector search, export generation) happens in the browser using Web Workers to maintain UI responsiveness.

### 3. Hybrid Search
Combining exact lexical matching (BM25) with semantic vector similarity provides the best search experience for hymn concordance use cases.

### 4. Progressive Enhancement
The application works with basic functionality immediately, with enhanced features (semantic search, full index) loading progressively.

## Technology Stack

```
Frontend:        Svelte 5 + SvelteKit
Language:        TypeScript (strict mode)
Styling:         Tailwind CSS
Embeddings:      Transformers.js (Xenova/multilingual-e5-small)
Vector Index:    HNSW (hnswlib-wasm)
Storage:         IndexedDB (primary), Cache API (assets), localStorage (settings)
Export:          SheetJS (xlsx), jsPDF (pdf), custom (csv, html)
Testing:         Vitest + Testing Library
Build:           Vite
```

## Architecture Diagram

```
+------------------------------------------------------------------+
|                        Presentation Layer                         |
|  +------------------+  +------------------+  +------------------+ |
|  | Search UI        |  | Browse UI        |  | Export UI        | |
|  | (Svelte)         |  | (Svelte)         |  | (Svelte)         | |
|  +------------------+  +------------------+  +------------------+ |
+------------------------------------------------------------------+
                                |
                                v
+------------------------------------------------------------------+
|                       Application Layer                           |
|  +------------------+  +------------------+  +------------------+ |
|  | SearchHymns      |  | BuildIndex       |  | GenerateExport   | |
|  | (Use Case)       |  | (Use Case)       |  | (Use Case)       | |
|  +------------------+  +------------------+  +------------------+ |
+------------------------------------------------------------------+
                                |
                                v
+------------------------------------------------------------------+
|                         Domain Layer                              |
|  +------------------+  +------------------+  +------------------+ |
|  | Hymn, Verse      |  | RelevanceCalc    |  | ScoreFusion      | |
|  | (Entities)       |  | (Service)        |  | (Service)        | |
|  +------------------+  +------------------+  +------------------+ |
+------------------------------------------------------------------+
                                |
                                v
+------------------------------------------------------------------+
|                      Infrastructure Layer                         |
|  +------------------+  +------------------+  +------------------+ |
|  | Transformers.js  |  | IndexedDB        |  | Service Worker   | |
|  | (Embedding)      |  | (Storage)        |  | (Offline)        | |
|  +------------------+  +------------------+  +------------------+ |
|  +------------------+  +------------------+  +------------------+ |
|  | HNSW Index       |  | XML Parsers      |  | Export Generators| |
|  | (Vector Search)  |  | (Data Import)    |  | (CSV/XLSX/PDF)   | |
|  +------------------+  +------------------+  +------------------+ |
+------------------------------------------------------------------+
```

## Data Flow

### Search Flow

```
User Query
    |
    v
Query Analyzer (extract Bible refs, keywords, phrases)
    |
    +---> BM25 Lexical Search (parallel)
    |         |
    +---> Vector Semantic Search (parallel)
    |         |
    +---> Bible Reference Lookup (parallel)
    |
    v
Score Fusion (Reciprocal Rank)
    |
    v
Ranked Results with Explanations
```

### Index Building Flow

```
XML Data Sources (Hymnbooks, Bible, Concordance)
    |
    v
XML Parser (Web Worker)
    |
    v
Domain Entities (Hymn, Verse, ConcordanceEntry)
    |
    +---> IndexedDB (structured storage)
    |
    +---> Embedding Service (Web Worker)
              |
              v
         Vector Embeddings
              |
              v
         HNSW Index Build
              |
              v
         IndexedDB (serialized index)
```

## Performance Targets

| Metric | Target |
|--------|--------|
| Initial Load (cached) | <1.5s |
| Search Response | <100ms |
| Index Build (full) | <30s |
| Export Generation | <5s for 10k rows |
| Offline Capability | 100% |
| Storage Usage | <300MB |

## Future Considerations

1. **Multi-language Support**: Architecture supports adding non-German hymnbooks
2. **Sync Capability**: Could add optional cloud sync without breaking offline-first
3. **AI Enhancement**: Claude-Flow integration for advanced concordance analysis
4. **Collaborative Features**: Shared annotations and custom concordance lists

## Related Documents

- `/docs/specifications/` - Detailed feature specifications
- `/docs/diagrams/` - Visual architecture diagrams (C4 model)
- `/docs/api/` - Internal API documentation

---

*ADRs follow the format described by Michael Nygard in "Documenting Architecture Decisions"*
