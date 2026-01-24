# ADR-004: Search Algorithm Design

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application must provide powerful search capabilities that combine:

1. **Exact Word Matching**: Find hymns containing specific German words or phrases
2. **Semantic Similarity**: Find thematically related hymns even without exact word matches
3. **Bible Reference Lookup**: Find hymns associated with specific verses or passages
4. **Keyword-Based Discovery**: Browse hymns by theological keywords/themes

### Search Scenarios

| Scenario | Input | Expected Output |
|----------|-------|-----------------|
| Bible Verse Search | "Johannes 3,16" | Hymns referencing this verse |
| Keyword Search | "Auferstehung" | Hymns about resurrection |
| Thematic Search | "God's love for sinners" | Semantically related hymns |
| Phrase Search | "feste Burg" | Hymns with exact phrase |
| Combined Search | "Taufe" + Bible ref | Hymns about baptism matching verse |

### Quality Requirements

- Precision: Relevant results should rank highly
- Recall: Should not miss obviously relevant hymns
- Speed: <100ms for typical searches
- Explainability: Users should understand why results matched

## Decision

**We will implement a Hybrid Search Algorithm combining BM25 lexical search with vector similarity, using Reciprocal Rank Fusion for score combination.**

### Algorithm Architecture

```
                         User Query
                              |
                              v
                    +-------------------+
                    |  Query Analyzer   |
                    |  - Language detect|
                    |  - Query type     |
                    |  - Extract refs   |
                    +-------------------+
                              |
            +-----------------+-----------------+
            |                 |                 |
            v                 v                 v
    +-------------+   +---------------+   +-------------+
    | BM25 Lexical|   | Vector Search |   | Reference   |
    | Search      |   | (HNSW)        |   | Lookup      |
    +-------------+   +---------------+   +-------------+
            |                 |                 |
            v                 v                 v
    +-------------+   +---------------+   +-------------+
    | Lexical     |   | Semantic      |   | Direct      |
    | Matches     |   | Matches       |   | Matches     |
    +-------------+   +---------------+   +-------------+
            |                 |                 |
            +-----------------+-----------------+
                              |
                              v
                    +-------------------+
                    | Score Fusion      |
                    | (Reciprocal Rank) |
                    +-------------------+
                              |
                              v
                    +-------------------+
                    | Result Ranking    |
                    | & Explanation     |
                    +-------------------+
                              |
                              v
                      Search Results
```

### Component Specifications

#### 1. Query Analyzer

```typescript
interface AnalyzedQuery {
  originalQuery: string;
  normalizedQuery: string;
  queryType: QueryType;
  bibleReferences: BibleReference[];
  keywords: string[];
  phrases: string[];           // Quoted phrases for exact match
  semanticQuery: string;       // For embedding
  boosts: QueryBoosts;
}

enum QueryType {
  BIBLE_REFERENCE = 'bible_reference',
  KEYWORD = 'keyword',
  FREE_TEXT = 'free_text',
  PHRASE = 'phrase',
  MIXED = 'mixed'
}

class QueryAnalyzer {
  analyze(query: string): AnalyzedQuery {
    const normalized = this.normalize(query);
    const bibleRefs = this.extractBibleReferences(query);
    const phrases = this.extractPhrases(query);  // "quoted text"
    const keywords = this.extractKeywords(normalized, phrases);

    return {
      originalQuery: query,
      normalizedQuery: normalized,
      queryType: this.classifyQuery(bibleRefs, phrases, keywords),
      bibleReferences: bibleRefs,
      keywords,
      phrases,
      semanticQuery: this.buildSemanticQuery(keywords, phrases),
      boosts: this.calculateBoosts(bibleRefs, phrases)
    };
  }

  private extractBibleReferences(query: string): BibleReference[] {
    // Match patterns like "Joh 3,16", "1. Mose 1:1", "Psalm 23"
    const patterns = [
      /(\d\.\s*)?([A-Za-zäöüÄÖÜß]+)\s*(\d+)[,:](\d+)(-(\d+))?/g,
      /(\d\.\s*)?([A-Za-zäöüÄÖÜß]+)\s*(\d+)/g  // Chapter only
    ];

    const refs: BibleReference[] = [];
    for (const pattern of patterns) {
      let match;
      while ((match = pattern.exec(query)) !== null) {
        refs.push(this.parseBibleRef(match));
      }
    }
    return refs;
  }

  private normalize(query: string): string {
    return query
      .toLowerCase()
      .replace(/[äÄ]/g, 'ae')
      .replace(/[öÖ]/g, 'oe')
      .replace(/[üÜ]/g, 'ue')
      .replace(/ß/g, 'ss')
      .trim();
  }
}
```

#### 2. BM25 Lexical Search

```typescript
interface BM25Config {
  k1: number;      // Term frequency saturation (1.2-2.0)
  b: number;       // Length normalization (0.75)
  delta: number;   // BM25+ delta for long documents
}

class BM25Index {
  private config: BM25Config = { k1: 1.5, b: 0.75, delta: 1.0 };
  private documents: Map<string, TokenizedDocument>;
  private idf: Map<string, number>;
  private avgDocLength: number;

  constructor(documents: HymnRecord[]) {
    this.buildIndex(documents);
  }

  private buildIndex(documents: HymnRecord[]): void {
    // Tokenize all documents
    this.documents = new Map();
    const docFreq = new Map<string, number>();
    let totalLength = 0;

    for (const doc of documents) {
      const tokens = this.tokenize(doc.text);
      const termFreq = this.computeTermFrequency(tokens);

      this.documents.set(doc.id, {
        id: doc.id,
        termFreq,
        length: tokens.length
      });

      totalLength += tokens.length;

      // Update document frequency
      for (const term of new Set(tokens)) {
        docFreq.set(term, (docFreq.get(term) || 0) + 1);
      }
    }

    this.avgDocLength = totalLength / documents.length;

    // Compute IDF
    this.idf = new Map();
    const N = documents.length;
    for (const [term, df] of docFreq) {
      // IDF with smoothing
      this.idf.set(term, Math.log((N - df + 0.5) / (df + 0.5) + 1));
    }
  }

  search(queryTerms: string[], limit: number = 50): ScoredResult[] {
    const scores: Map<string, number> = new Map();

    for (const [docId, doc] of this.documents) {
      let score = 0;

      for (const term of queryTerms) {
        const tf = doc.termFreq.get(term) || 0;
        if (tf === 0) continue;

        const idf = this.idf.get(term) || 0;
        const { k1, b, delta } = this.config;
        const lengthNorm = 1 - b + b * (doc.length / this.avgDocLength);

        // BM25+ formula
        score += idf * ((tf * (k1 + 1)) / (tf + k1 * lengthNorm) + delta);
      }

      if (score > 0) {
        scores.set(docId, score);
      }
    }

    return this.rankResults(scores, limit);
  }

  private tokenize(text: string): string[] {
    return text
      .toLowerCase()
      .replace(/[^\wäöüß]/g, ' ')
      .split(/\s+/)
      .filter(t => t.length > 1)
      .map(t => this.stem(t));
  }

  private stem(word: string): string {
    // German stemmer (simplified Snowball)
    // Remove common German suffixes
    const suffixes = ['ung', 'heit', 'keit', 'schaft', 'lich', 'ig', 'isch', 'en', 'er', 'es', 'e'];
    for (const suffix of suffixes) {
      if (word.length > suffix.length + 2 && word.endsWith(suffix)) {
        return word.slice(0, -suffix.length);
      }
    }
    return word;
  }
}
```

#### 3. Vector Similarity Search

```typescript
class SemanticSearch {
  constructor(
    private embeddingService: EmbeddingPort,
    private vectorIndex: VectorIndexPort
  ) {}

  async search(query: string, limit: number = 50): Promise<ScoredResult[]> {
    // Generate query embedding
    const queryEmbedding = await this.embeddingService.generateEmbedding(query);

    // HNSW search
    const results = await this.vectorIndex.search(queryEmbedding, limit * 2);

    return results.map(r => ({
      id: r.id,
      score: r.score,
      matchType: 'semantic'
    }));
  }
}
```

#### 4. Bible Reference Lookup

```typescript
class BibleReferenceMatcher {
  constructor(
    private concordanceRepo: ConcordanceRepository
  ) {}

  async findHymnsByReference(ref: BibleReference): Promise<ScoredResult[]> {
    // Direct concordance lookup
    const directMatches = await this.concordanceRepo.findByVerse(
      ref.book,
      ref.chapter,
      ref.verse
    );

    // Also check adjacent verses (context)
    const contextMatches = await this.findContextMatches(ref);

    return this.scoreReferenceMatches(directMatches, contextMatches);
  }

  private scoreReferenceMatches(
    direct: ConcordanceEntry[],
    context: ConcordanceEntry[]
  ): ScoredResult[] {
    const scores = new Map<string, number>();

    // Direct matches get high scores
    for (const entry of direct) {
      scores.set(entry.hymnId, 1.0);
    }

    // Context matches get lower scores
    for (const entry of context) {
      if (!scores.has(entry.hymnId)) {
        scores.set(entry.hymnId, 0.5);
      }
    }

    return Array.from(scores.entries()).map(([id, score]) => ({
      id,
      score,
      matchType: 'reference'
    }));
  }
}
```

#### 5. Reciprocal Rank Fusion

```typescript
interface FusionConfig {
  k: number;                    // RRF constant (typically 60)
  weights: {
    lexical: number;           // BM25 weight
    semantic: number;          // Vector similarity weight
    reference: number;         // Bible reference weight
  };
}

class ScoreFusion {
  private config: FusionConfig = {
    k: 60,
    weights: {
      lexical: 0.4,
      semantic: 0.4,
      reference: 0.8  // Higher weight for direct references
    }
  };

  fuse(
    lexicalResults: ScoredResult[],
    semanticResults: ScoredResult[],
    referenceResults: ScoredResult[]
  ): FusedResult[] {
    const fusedScores = new Map<string, FusionScore>();

    // Process each result set
    this.processResults(lexicalResults, 'lexical', fusedScores);
    this.processResults(semanticResults, 'semantic', fusedScores);
    this.processResults(referenceResults, 'reference', fusedScores);

    // Calculate final scores
    return Array.from(fusedScores.values())
      .map(fs => this.calculateFinalScore(fs))
      .sort((a, b) => b.finalScore - a.finalScore);
  }

  private processResults(
    results: ScoredResult[],
    source: keyof FusionConfig['weights'],
    fusedScores: Map<string, FusionScore>
  ): void {
    results.forEach((result, rank) => {
      if (!fusedScores.has(result.id)) {
        fusedScores.set(result.id, {
          id: result.id,
          ranks: {},
          scores: {},
          matchTypes: new Set()
        });
      }

      const fs = fusedScores.get(result.id)!;
      fs.ranks[source] = rank + 1;  // 1-indexed rank
      fs.scores[source] = result.score;
      fs.matchTypes.add(source);
    });
  }

  private calculateFinalScore(fs: FusionScore): FusedResult {
    let rrfScore = 0;

    for (const [source, weight] of Object.entries(this.config.weights)) {
      const rank = fs.ranks[source as keyof typeof fs.ranks];
      if (rank !== undefined) {
        // RRF formula: weight * 1/(k + rank)
        rrfScore += weight * (1 / (this.config.k + rank));
      }
    }

    return {
      id: fs.id,
      finalScore: rrfScore,
      componentScores: fs.scores,
      matchTypes: Array.from(fs.matchTypes),
      explanation: this.generateExplanation(fs)
    };
  }

  private generateExplanation(fs: FusionScore): string {
    const parts: string[] = [];

    if (fs.matchTypes.has('reference')) {
      parts.push('Bible reference match');
    }
    if (fs.matchTypes.has('lexical')) {
      parts.push(`keyword match (score: ${fs.scores.lexical?.toFixed(2)})`);
    }
    if (fs.matchTypes.has('semantic')) {
      parts.push(`thematic similarity (${(fs.scores.semantic! * 100).toFixed(0)}%)`);
    }

    return `Matched via: ${parts.join(', ')}`;
  }
}
```

### Score Normalization

```typescript
class ScoreNormalizer {
  // Min-max normalization to 0-1 range
  normalize(scores: number[]): number[] {
    if (scores.length === 0) return [];

    const min = Math.min(...scores);
    const max = Math.max(...scores);

    if (max === min) {
      return scores.map(() => 1.0);
    }

    return scores.map(s => (s - min) / (max - min));
  }

  // Percentile-based normalization (more robust to outliers)
  normalizePercentile(scores: number[]): number[] {
    if (scores.length === 0) return [];

    const sorted = [...scores].sort((a, b) => a - b);

    return scores.map(s => {
      const rank = sorted.filter(x => x <= s).length;
      return rank / sorted.length;
    });
  }
}
```

### Complete Search Orchestrator

```typescript
class HymnSearchService {
  constructor(
    private queryAnalyzer: QueryAnalyzer,
    private bm25Index: BM25Index,
    private semanticSearch: SemanticSearch,
    private referenceMatcher: BibleReferenceMatcher,
    private scoreFusion: ScoreFusion,
    private hymnRepo: HymnRepository
  ) {}

  async search(query: string, options: SearchOptions = {}): Promise<SearchResults> {
    const startTime = performance.now();

    // 1. Analyze query
    const analyzed = this.queryAnalyzer.analyze(query);

    // 2. Execute searches in parallel
    const [lexicalResults, semanticResults, referenceResults] = await Promise.all([
      this.executeLexicalSearch(analyzed),
      this.executeSemanticSearch(analyzed),
      this.executeReferenceSearch(analyzed)
    ]);

    // 3. Fuse results
    const fusedResults = this.scoreFusion.fuse(
      lexicalResults,
      semanticResults,
      referenceResults
    );

    // 4. Apply filters and pagination
    const filteredResults = this.applyFilters(fusedResults, options);
    const paginatedResults = this.paginate(filteredResults, options);

    // 5. Hydrate with full hymn data
    const hymns = await this.hymnRepo.getByIds(
      paginatedResults.map(r => r.id)
    );

    const endTime = performance.now();

    return {
      query: analyzed,
      results: this.mergeResultsWithHymns(paginatedResults, hymns),
      totalCount: filteredResults.length,
      searchTimeMs: endTime - startTime,
      facets: this.computeFacets(filteredResults)
    };
  }

  private async executeLexicalSearch(query: AnalyzedQuery): Promise<ScoredResult[]> {
    if (query.keywords.length === 0 && query.phrases.length === 0) {
      return [];
    }

    const terms = [
      ...query.keywords,
      ...query.phrases.flatMap(p => p.split(' '))
    ];

    return this.bm25Index.search(terms);
  }

  private async executeSemanticSearch(query: AnalyzedQuery): Promise<ScoredResult[]> {
    if (!query.semanticQuery) {
      return [];
    }

    return this.semanticSearch.search(query.semanticQuery);
  }

  private async executeReferenceSearch(query: AnalyzedQuery): Promise<ScoredResult[]> {
    if (query.bibleReferences.length === 0) {
      return [];
    }

    const allResults: ScoredResult[] = [];
    for (const ref of query.bibleReferences) {
      const results = await this.referenceMatcher.findHymnsByReference(ref);
      allResults.push(...results);
    }

    return this.deduplicateResults(allResults);
  }
}
```

## Consequences

### Positive

1. **High Relevance**: Combination of exact and semantic matching captures diverse user intents
2. **Explainability**: Users see why results matched
3. **Performance**: Parallel execution keeps search fast
4. **Flexibility**: Easy to tune weights and add new signals
5. **German Language Support**: BM25 with German stemmer handles umlauts and compounds

### Negative

1. **Complexity**: Multiple search paths increase code complexity
2. **Tuning Required**: Weights and parameters need empirical tuning
3. **Memory Usage**: BM25 index + vector index both in memory
4. **Potential Conflicts**: Lexical and semantic scores may disagree

### Mitigations

- Comprehensive testing with German hymn queries
- User feedback mechanism to improve rankings
- A/B testing infrastructure for parameter tuning
- Clear documentation of scoring logic

## Alternatives Considered

### Semantic Search Only

**Pros:**
- Simpler architecture
- Handles paraphrasing well

**Cons:**
- Misses exact keyword matches
- Less explainable
- Can't handle phrase queries

**Why Rejected:** Users expect exact matches to rank highly.

### BM25 Only (No Semantic)

**Pros:**
- Simpler, faster
- Highly explainable
- Works offline easily

**Cons:**
- No thematic understanding
- Misses synonyms and paraphrases
- Poor for discovery

**Why Rejected:** Semantic similarity is core to concordance value.

### Learning-to-Rank (LTR)

**Pros:**
- Can learn optimal weights from user feedback
- Potentially better relevance

**Cons:**
- Requires training data
- More complex infrastructure
- Harder to explain

**Why Rejected:** Initial version needs simpler approach; could add later.

### Elasticsearch/MeiliSearch

**Pros:**
- Battle-tested hybrid search
- Rich query DSL

**Cons:**
- Requires server
- Can't work offline

**Why Rejected:** Offline requirement rules out server-based solutions.

## Implementation Notes

### Testing Strategy

```typescript
// Example test cases for search quality
const testCases: SearchTestCase[] = [
  {
    query: 'Johannes 3,16',
    mustContain: ['egb-341'],  // Known hymn referencing this verse
    mustRankHighly: ['egb-341']
  },
  {
    query: 'Auferstehung',
    mustContain: ['egb-99', 'egb-100'],  // Easter hymns
    semanticlyRelated: ['egb-98']  // Should also appear
  },
  {
    query: '"feste Burg"',
    mustBeFirst: ['egb-362']  // Ein feste Burg ist unser Gott
  }
];
```

### Performance Monitoring

```typescript
interface SearchMetrics {
  queryAnalysisMs: number;
  lexicalSearchMs: number;
  semanticSearchMs: number;
  referenceSearchMs: number;
  fusionMs: number;
  hydrationMs: number;
  totalMs: number;
}
```

## References

- Robertson, S. E., & Walker, S. (1994). "BM25" in TREC-3
- Cormack, G. V., et al. (2009). "Reciprocal Rank Fusion"
- Reimers, N., & Gurevych, I. (2019). "Sentence-BERT"
