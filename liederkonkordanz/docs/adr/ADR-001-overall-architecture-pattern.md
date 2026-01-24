# ADR-001: Overall Architecture Pattern

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz project requires an architecture that supports:

1. **Offline-first operation** - The app must function completely without network connectivity
2. **Complex search capabilities** - Both semantic (vector) and exact-match searching
3. **Data processing** - XML parsing, vector embedding generation, caching
4. **Multiple export formats** - CSV, HTML with embedded functionality
5. **Future extensibility** - Potential for additional hymnbooks, languages, or features
6. **Browser-based execution** - All processing happens client-side

The architecture must cleanly separate concerns to enable:
- Swapping embedding providers (local vs cloud)
- Changing storage backends
- Adding new export formats
- Testing components in isolation

## Decision

**We will use Clean Architecture with Offline-First Adaptations.**

### Architecture Layers

```
+----------------------------------------------------------+
|                    Presentation Layer                      |
|  (UI Components, Event Handlers, State Management)        |
+----------------------------------------------------------+
                            |
                            v
+----------------------------------------------------------+
|                   Application Layer                        |
|  (Use Cases: SearchHymns, GenerateExport, BuildIndex)     |
+----------------------------------------------------------+
                            |
                            v
+----------------------------------------------------------+
|                     Domain Layer                           |
|  (Entities: Hymn, BibleVerse, Concordance, SearchResult)  |
|  (Domain Services: RelevanceCalculator, ScoreNormalizer)  |
+----------------------------------------------------------+
                            |
                            v
+----------------------------------------------------------+
|                  Infrastructure Layer                      |
|  (Repositories, Embedding Adapters, Storage Adapters)     |
|  (XML Parsers, Export Generators, Service Workers)        |
+----------------------------------------------------------+
```

### Key Architectural Decisions

1. **Dependency Rule**: Dependencies point inward only. Domain layer has zero external dependencies.

2. **Port/Adapter Pattern for External Services**:
   ```typescript
   // Port (in Domain)
   interface EmbeddingPort {
     generateEmbedding(text: string): Promise<Float32Array>;
     computeSimilarity(a: Float32Array, b: Float32Array): number;
   }

   // Adapter (in Infrastructure)
   class TransformersJsEmbeddingAdapter implements EmbeddingPort { }
   class ONNXEmbeddingAdapter implements EmbeddingPort { }
   ```

3. **Offline-First Data Flow**:
   ```
   XML Sources --> Parser --> Domain Entities --> IndexedDB Cache
                                                       |
                                                       v
   User Query --> Use Case --> Repository --> Cached Data + Vector Index
                     |
                     v
               Search Results --> UI
   ```

4. **Service Worker Integration**: Infrastructure layer includes a service worker that:
   - Caches static assets
   - Intercepts and caches XML data
   - Manages background vector index updates

### Module Structure

```
src/
  domain/
    entities/           # Hymn, BibleVerse, Concordance, SearchResult
    services/           # RelevanceCalculator, ScoreNormalizer
    ports/              # EmbeddingPort, StoragePort, ExportPort
    value-objects/      # HymnReference, BibleReference, Score

  application/
    use-cases/          # SearchHymns, GenerateExport, BuildVectorIndex
    dto/                # SearchQueryDTO, ExportOptionsDTO

  infrastructure/
    adapters/
      embedding/        # TransformersJs, ONNX, CloudAPI adapters
      storage/          # IndexedDB, LocalStorage adapters
      export/           # CSV, HTML generators
    parsers/            # XML parsers for hymnbooks, Bible, concordance
    workers/            # Service worker, Web workers for heavy processing

  presentation/
    components/         # UI components
    state/              # Application state management
    hooks/              # Custom hooks (if React) or composables (if Vue)
```

## Consequences

### Positive

1. **Testability**: Each layer can be tested independently with mocks
2. **Flexibility**: Easy to swap implementations (e.g., different embedding providers)
3. **Offline Resilience**: Clear separation allows offline-specific adapters
4. **Maintainability**: Changes to one layer don't cascade to others
5. **Domain Focus**: Business logic is isolated and protected from technical concerns

### Negative

1. **Initial Complexity**: More boilerplate code than a simpler architecture
2. **Learning Curve**: Team members must understand layer responsibilities
3. **Potential Over-engineering**: For a relatively small app, this may seem heavy

### Mitigations

- Use code generation for repetitive patterns
- Document layer responsibilities clearly
- Start with minimal implementations, add complexity as needed

## Alternatives Considered

### Hexagonal Architecture (Ports and Adapters)

**Pros:**
- Excellent for swappable external dependencies
- Clear port definitions

**Cons:**
- Less guidance on internal application structure
- Domain and application logic can become tangled

**Why Rejected:** Clean Architecture provides clearer internal structure while maintaining port/adapter benefits.

### Simple Layered Architecture

**Pros:**
- Easier to understand
- Less initial code

**Cons:**
- Dependencies can flow in both directions
- Harder to test in isolation
- Tight coupling between layers

**Why Rejected:** Doesn't provide sufficient isolation for offline-first requirements and swappable components.

### Micro-Frontend / Module Federation

**Pros:**
- Independent deployment of features
- Team autonomy

**Cons:**
- Overkill for single-team project
- Complexity in shared state management

**Why Rejected:** Project scope doesn't warrant this level of isolation.

## Implementation Notes

### Dependency Injection

Use a simple DI container or factory functions:

```typescript
// Factory for creating use cases with injected dependencies
function createSearchHymnsUseCase(
  embeddingAdapter: EmbeddingPort,
  hymnRepository: HymnRepository,
  vectorIndex: VectorIndexPort
): SearchHymnsUseCase {
  return new SearchHymnsUseCase(embeddingAdapter, hymnRepository, vectorIndex);
}
```

### Web Worker Strategy

Heavy operations run in Web Workers to keep UI responsive:

- Vector embedding generation
- HNSW index building
- Large XML parsing
- Export file generation

### State Management Alignment

Application state should reflect domain concepts:

```typescript
interface AppState {
  searchQuery: SearchQuery | null;
  searchResults: SearchResult[];
  indexStatus: IndexStatus;
  exportProgress: ExportProgress | null;
}
```

## References

- Martin, R. C. (2017). Clean Architecture
- Cockburn, A. (2005). Hexagonal Architecture
- Offline-First Web Development patterns
