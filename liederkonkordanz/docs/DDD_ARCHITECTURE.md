# LiederKonkordanz Domain-Driven Design Architecture

**Document Version:** 1.0
**Date:** 2026-01-24
**Status:** Approved
**Related ADRs:** ADR-001 through ADR-006

---

## Table of Contents

1. [Executive Summary](#1-executive-summary)
2. [Strategic Design](#2-strategic-design)
   - [Bounded Contexts Map](#21-bounded-contexts-map)
   - [Context Relationships](#22-context-relationships)
   - [Shared Kernel](#23-shared-kernel)
3. [Tactical Design](#3-tactical-design)
   - [Aggregate Definitions](#31-aggregate-definitions)
   - [Entity Specifications](#32-entity-specifications)
   - [Value Objects](#33-value-objects)
   - [Domain Services](#34-domain-services)
4. [Domain Events](#4-domain-events)
   - [Event Catalog](#41-event-catalog)
   - [Event Flow Diagrams](#42-event-flow-diagrams)
5. [Anti-Corruption Layers](#5-anti-corruption-layers)
   - [XML Import Adapters](#51-xml-import-adapters)
   - [Canonical Model Transformation](#52-canonical-model-transformation)
6. [CQRS Implementation](#6-cqrs-implementation)
   - [Command Model](#61-command-model)
   - [Query Model](#62-query-model)
   - [Event Store](#63-event-store)
7. [Hexagonal Architecture Ports](#7-hexagonal-architecture-ports)
   - [Port Definitions](#71-port-definitions)
   - [Adapter Catalog](#72-adapter-catalog)
8. [Repository Interfaces](#8-repository-interfaces)
9. [Ubiquitous Language Glossary](#9-ubiquitous-language-glossary)
10. [Module Structure](#10-module-structure)

---

## 1. Executive Summary

LiederKonkordanz is a German hymn concordance tool that matches Bible verses and keywords to hymn stanzas using semantic vector search. This document defines the Domain-Driven Design architecture that governs the system's structure.

### Architectural Principles

1. **Domain Centricity**: Business logic resides in the domain layer with zero external dependencies
2. **Offline-First**: All operations function without network connectivity
3. **Hexagonal Ports**: External dependencies accessed through well-defined interfaces
4. **Event-Driven**: Domain events enable loose coupling between bounded contexts
5. **CQRS Light**: Separate read and write models for search optimization

### Quality Attributes

| Attribute | Target | Rationale |
|-----------|--------|-----------|
| Search Latency | <100ms | Responsive user experience |
| Offline Capability | 100% | Core requirement |
| Memory Usage | <250MB | Browser constraints |
| Initial Load | <5s | Acceptable first-run experience |

---

## 2. Strategic Design

### 2.1 Bounded Contexts Map

```
+------------------------------------------------------------------+
|                    LIEDERKONKORDANZ SYSTEM                        |
+------------------------------------------------------------------+

  +---------------------+       +---------------------+
  |   HYMNAL CONTEXT    |       |  SCRIPTURE CONTEXT  |
  |                     |       |                     |
  | - Hymnal            |       | - BibleBook         |
  | - Song              |       | - Chapter           |
  | - Stanza            |       | - BibleVerse        |
  | - Theme             |       | - ConcordanceEntry  |
  | - Melody            |       | - Keyword           |
  +----------+----------+       +----------+----------+
             |                             |
             |    +-------------------+    |
             +--->|   SHARED KERNEL   |<---+
                  |                   |
                  | - TextContent     |
                  | - EmbeddingVector |
                  | - LanguageDE      |
                  | - Reference       |
                  +--------+----------+
                           |
             +-------------+-------------+
             |                           |
  +----------v----------+     +----------v----------+
  |   SEARCH CONTEXT    |     |   EXPORT CONTEXT    |
  |                     |     |                     |
  | - SearchQuery       |     | - ExportJob         |
  | - SearchResult      |     | - ExportFormat      |
  | - VectorIndex       |     | - ConcordanceList   |
  | - RelevanceScore    |     | - Formatter         |
  | - RankingAlgorithm  |     | - Generator         |
  +----------+----------+     +---------------------+
             |
  +----------v----------+
  | CONFIGURATION CTX   |
  |                     |
  | - UserSettings      |
  | - SearchConfig      |
  | - DisplayPrefs      |
  | - ThresholdConfig   |
  +---------------------+
```

### 2.2 Context Relationships

| Upstream Context | Downstream Context | Relationship Type | Description |
|-----------------|-------------------|-------------------|-------------|
| Hymnal | Search | Conformist | Search conforms to Hymnal's model for hymn data |
| Scripture | Search | Conformist | Search conforms to Scripture's model for verses |
| Search | Export | Customer-Supplier | Export requests data from Search on demand |
| Configuration | All | Published Language | Settings API consumed by all contexts |
| Shared Kernel | All | Shared Kernel | Common value objects used across contexts |

### 2.3 Shared Kernel

The Shared Kernel contains value objects and types that must remain consistent across all bounded contexts.

```typescript
// shared-kernel/types.ts

/** ISO 639-1 language code, restricted to German for this application */
type LanguageCode = 'de';

/** Embedding vector with fixed dimensionality */
interface EmbeddingVector {
  readonly data: Float32Array;
  readonly dimension: 384;  // MiniLM-L6 dimension
  readonly modelVersion: string;
}

/** Normalized text content with original and searchable forms */
interface TextContent {
  readonly original: string;
  readonly normalized: string;  // Lowercased, umlauts converted
  readonly language: LanguageCode;
}

/** Universal reference identifier */
interface Reference {
  readonly type: 'hymn' | 'verse' | 'keyword';
  readonly id: string;
  readonly displayLabel: string;
}

/** Immutable timestamp with timezone */
type Timestamp = Readonly<{
  value: number;  // Unix epoch milliseconds
  timezone: 'UTC';
}>;
```

---

## 3. Tactical Design

### 3.1 Aggregate Definitions

#### 3.1.1 Hymnal Aggregate

**Aggregate Root:** `Hymnal`

```
Hymnal (Aggregate Root)
├── HymnalId: Identity
├── Name: string
├── Abbreviation: string (e.g., "EGB", "GL")
├── Publisher: string
├── Year: number
├── Language: LanguageCode
└── Songs[]: Song (Entity)
    ├── SongId: Identity
    ├── Number: SongNumber (Value Object)
    ├── Title: string
    ├── FirstLine: string
    ├── Author: Author (Value Object)
    ├── MelodyRef: MelodyReference (Value Object)
    ├── ThemeRefs[]: ThemeReference (Value Object)
    └── Stanzas[]: Stanza (Value Object)
        ├── Number: number
        ├── Text: TextContent
        └── Embedding: EmbeddingVector
```

**Invariants:**
1. Song numbers must be unique within a Hymnal
2. Each Song must have at least one Stanza
3. Stanza numbers must be sequential starting from 1
4. All text content must be in German (de)

**Repository Interface:**
```typescript
interface HymnalRepository {
  findById(id: HymnalId): Promise<Hymnal | null>;
  findByAbbreviation(abbrev: string): Promise<Hymnal | null>;
  findAll(): Promise<Hymnal[]>;
  save(hymnal: Hymnal): Promise<void>;
  getSongsByHymnal(hymnalId: HymnalId): Promise<Song[]>;
  findSongByNumber(hymnalId: HymnalId, number: SongNumber): Promise<Song | null>;
}
```

---

#### 3.1.2 Scripture Aggregate

**Aggregate Root:** `BibleBook`

```
BibleBook (Aggregate Root)
├── BookId: Identity
├── Name: string (e.g., "Genesis", "1. Mose")
├── Abbreviation: string (e.g., "Gen", "1Mo")
├── Testament: 'old' | 'new'
├── CanonicalOrder: number (1-66)
└── Chapters[]: Chapter (Entity)
    ├── ChapterId: Identity
    ├── Number: number
    └── Verses[]: BibleVerse (Value Object)
        ├── Number: number
        ├── Text: TextContent
        └── Embedding: EmbeddingVector
```

**Invariants:**
1. Chapter numbers must be sequential within a book
2. Verse numbers must be sequential within a chapter
3. Canonical order must be 1-66 (Protestant canon)

**Repository Interface:**
```typescript
interface ScriptureRepository {
  findBookById(id: BookId): Promise<BibleBook | null>;
  findBookByAbbreviation(abbrev: string): Promise<BibleBook | null>;
  findAllBooks(): Promise<BibleBook[]>;
  getVerse(book: string, chapter: number, verse: number): Promise<BibleVerse | null>;
  getVerseRange(book: string, chapter: number, start: number, end: number): Promise<BibleVerse[]>;
  getChapter(book: string, chapter: number): Promise<Chapter | null>;
}
```

---

#### 3.1.3 Concordance Aggregate

**Aggregate Root:** `ConcordanceEntry`

```
ConcordanceEntry (Aggregate Root)
├── EntryId: Identity
├── Keyword: Keyword (Value Object)
│   ├── Term: string
│   ├── NormalizedTerm: string
│   ├── HebrewStrong: string | null
│   └── GreekStrong: string | null
├── Category: KeywordCategory (Value Object)
├── TotalOccurrences: number
├── Description: string
└── References[]: ConcordanceReference (Value Object)
    ├── VerseRef: BibleReference
    ├── HymnRefs[]: HymnReference
    ├── MatchType: 'direct' | 'thematic' | 'allusion'
    └── Confidence: number (0-1)
```

**Invariants:**
1. TotalOccurrences must equal sum of verse occurrences
2. Each reference must have at least one HymnRef or be marked for future linking
3. Confidence must be between 0 and 1

**Repository Interface:**
```typescript
interface ConcordanceRepository {
  findByKeyword(keyword: string): Promise<ConcordanceEntry | null>;
  findByCategory(category: KeywordCategory): Promise<ConcordanceEntry[]>;
  findByVerseReference(ref: BibleReference): Promise<ConcordanceEntry[]>;
  findHymnsByVerse(book: string, chapter: number, verse: number): Promise<HymnReference[]>;
  findVersesByHymn(hymnId: HymnId): Promise<BibleReference[]>;
  searchKeywords(query: string, limit: number): Promise<ConcordanceEntry[]>;
}
```

---

#### 3.1.4 Search Session Aggregate

**Aggregate Root:** `SearchSession`

```
SearchSession (Aggregate Root)
├── SessionId: Identity
├── CreatedAt: Timestamp
├── Query: SearchQuery (Value Object)
│   ├── OriginalText: string
│   ├── NormalizedText: string
│   ├── QueryType: QueryType
│   ├── BibleReferences[]: BibleReference
│   ├── Keywords[]: string
│   └── Phrases[]: string
├── Configuration: SearchConfiguration (Value Object)
│   ├── SemanticWeight: number
│   ├── LexicalWeight: number
│   ├── ReferenceWeight: number
│   ├── MinRelevance: number
│   └── MaxResults: number
├── Results[]: SearchResult (Entity)
│   ├── ResultId: Identity
│   ├── HymnRef: HymnReference
│   ├── FinalScore: number
│   ├── ComponentScores: ScoreBreakdown
│   ├── MatchTypes[]: MatchType
│   └── Explanation: string
└── Metrics: SearchMetrics (Value Object)
    ├── TotalResults: number
    ├── SearchTimeMs: number
    └── IndexVersion: string
```

**Invariants:**
1. Results must be ordered by FinalScore descending
2. All scores must be normalized to 0-1 range
3. SearchTimeMs must be less than configured timeout (default 5000ms)

---

#### 3.1.5 Export Job Aggregate

**Aggregate Root:** `ExportJob`

```
ExportJob (Aggregate Root)
├── JobId: Identity
├── CreatedAt: Timestamp
├── CompletedAt: Timestamp | null
├── Status: ExportStatus
├── ListType: ListType (Value Object)
├── Format: ExportFormat
├── Scope: ExportScope (Value Object)
│   ├── BibleBooks[]: string
│   ├── ChapterRanges[]: ChapterRange
│   ├── Keywords[]: string
│   ├── Hymnbooks[]: string
│   └── MinRelevance: number
├── Options: ExportOptions (Value Object)
├── Progress: ExportProgress (Value Object)
│   ├── Phase: ExportPhase
│   ├── RowsProcessed: number
│   ├── TotalRows: number
│   └── BytesGenerated: number
└── Output: ExportOutput (Value Object) | null
    ├── Blob: Blob
    ├── Filename: string
    ├── MimeType: string
    └── Size: number
```

**Invariants:**
1. Status progression: pending -> processing -> completed | failed
2. Output is null until Status is 'completed'
3. Progress.RowsProcessed <= Progress.TotalRows

---

### 3.2 Entity Specifications

#### Song Entity (within Hymnal Aggregate)

```typescript
interface Song {
  readonly id: SongId;
  readonly number: SongNumber;
  readonly title: string;
  readonly firstLine: string;
  readonly author: Author | null;
  readonly melodyRef: MelodyReference | null;
  readonly themeRefs: readonly ThemeReference[];
  readonly stanzas: readonly Stanza[];

  // Computed properties
  readonly fullText: string;  // All stanzas concatenated
  readonly stanzaCount: number;

  // Domain methods
  getStanza(number: number): Stanza | null;
  containsText(query: string): boolean;
  matchesTheme(theme: ThemeReference): boolean;
}
```

#### SearchResult Entity (within SearchSession Aggregate)

```typescript
interface SearchResult {
  readonly id: ResultId;
  readonly hymnRef: HymnReference;
  readonly finalScore: number;
  readonly componentScores: ScoreBreakdown;
  readonly matchTypes: readonly MatchType[];
  readonly explanation: string;
  readonly matchedStanzas: readonly number[];
  readonly highlightedText: string | null;

  // Domain methods
  isSemanticMatch(): boolean;
  isLexicalMatch(): boolean;
  isReferenceMatch(): boolean;
  getConfidenceLevel(): 'high' | 'medium' | 'low';
}
```

---

### 3.3 Value Objects

#### BibleReference

```typescript
class BibleReference {
  private constructor(
    readonly book: string,
    readonly bookAbbrev: string,
    readonly chapter: number,
    readonly verseStart: number,
    readonly verseEnd: number | null
  ) {
    this.validate();
  }

  static create(book: string, chapter: number, verse: number): BibleReference;
  static createRange(book: string, chapter: number, start: number, end: number): BibleReference;
  static parse(reference: string): BibleReference;  // "Joh 3,16" -> BibleReference

  private validate(): void {
    if (this.chapter < 1) throw new InvalidBibleReferenceError('Chapter must be positive');
    if (this.verseStart < 1) throw new InvalidBibleReferenceError('Verse must be positive');
    if (this.verseEnd !== null && this.verseEnd < this.verseStart) {
      throw new InvalidBibleReferenceError('End verse must be >= start verse');
    }
  }

  toString(): string {
    const verse = this.verseEnd
      ? `${this.verseStart}-${this.verseEnd}`
      : String(this.verseStart);
    return `${this.bookAbbrev} ${this.chapter},${verse}`;
  }

  toGermanFormat(): string {
    return `${this.book} ${this.chapter},${this.verseStart}`;
  }

  equals(other: BibleReference): boolean {
    return this.book === other.book
      && this.chapter === other.chapter
      && this.verseStart === other.verseStart
      && this.verseEnd === other.verseEnd;
  }

  contains(other: BibleReference): boolean {
    if (this.book !== other.book || this.chapter !== other.chapter) return false;
    const end = this.verseEnd ?? this.verseStart;
    return other.verseStart >= this.verseStart && other.verseStart <= end;
  }
}
```

#### HymnReference

```typescript
class HymnReference {
  private constructor(
    readonly hymnalAbbrev: string,
    readonly songNumber: SongNumber,
    readonly stanzaNumber: number | null
  ) {}

  static create(hymnal: string, number: number, stanza?: number): HymnReference;
  static parse(reference: string): HymnReference;  // "EGB 341,3" -> HymnReference

  toString(): string {
    const stanza = this.stanzaNumber ? `,${this.stanzaNumber}` : '';
    return `${this.hymnalAbbrev} ${this.songNumber}${stanza}`;
  }

  toDisplayString(): string {
    return `${this.hymnalAbbrev} Nr. ${this.songNumber}`;
  }

  equals(other: HymnReference): boolean {
    return this.hymnalAbbrev === other.hymnalAbbrev
      && this.songNumber.equals(other.songNumber)
      && this.stanzaNumber === other.stanzaNumber;
  }
}
```

#### SongNumber

```typescript
class SongNumber {
  private constructor(
    readonly main: number,
    readonly suffix: string | null  // For "341a", "341b"
  ) {
    if (main < 1) throw new InvalidSongNumberError('Song number must be positive');
  }

  static create(number: number): SongNumber;
  static parse(str: string): SongNumber;  // "341a" -> SongNumber(341, "a")

  toString(): string {
    return this.suffix ? `${this.main}${this.suffix}` : String(this.main);
  }

  compareTo(other: SongNumber): number {
    if (this.main !== other.main) return this.main - other.main;
    if (this.suffix === other.suffix) return 0;
    if (this.suffix === null) return -1;
    if (other.suffix === null) return 1;
    return this.suffix.localeCompare(other.suffix);
  }

  equals(other: SongNumber): boolean {
    return this.main === other.main && this.suffix === other.suffix;
  }
}
```

#### RelevanceScore

```typescript
class RelevanceScore {
  private constructor(
    readonly value: number,
    readonly confidence: number
  ) {
    if (value < 0 || value > 1) throw new InvalidScoreError('Score must be 0-1');
    if (confidence < 0 || confidence > 1) throw new InvalidScoreError('Confidence must be 0-1');
  }

  static create(value: number, confidence: number = 1.0): RelevanceScore;
  static zero(): RelevanceScore { return new RelevanceScore(0, 1); }
  static perfect(): RelevanceScore { return new RelevanceScore(1, 1); }

  toPercentage(): number {
    return Math.round(this.value * 100);
  }

  isAboveThreshold(threshold: number): boolean {
    return this.value >= threshold;
  }

  adjustByConfidence(): number {
    return this.value * this.confidence;
  }

  getLevel(): 'high' | 'medium' | 'low' {
    if (this.value >= 0.8) return 'high';
    if (this.value >= 0.5) return 'medium';
    return 'low';
  }
}
```

#### ScoreBreakdown

```typescript
class ScoreBreakdown {
  private constructor(
    readonly lexical: number | null,
    readonly semantic: number | null,
    readonly reference: number | null
  ) {}

  static create(scores: { lexical?: number; semantic?: number; reference?: number }): ScoreBreakdown;

  get dominantType(): 'lexical' | 'semantic' | 'reference' | 'mixed' {
    const scores = [
      { type: 'lexical' as const, value: this.lexical ?? 0 },
      { type: 'semantic' as const, value: this.semantic ?? 0 },
      { type: 'reference' as const, value: this.reference ?? 0 }
    ].sort((a, b) => b.value - a.value);

    if (scores[0].value > scores[1].value * 1.5) return scores[0].type;
    return 'mixed';
  }

  toExplanation(): string {
    const parts: string[] = [];
    if (this.reference !== null && this.reference > 0) {
      parts.push('Bible reference match');
    }
    if (this.lexical !== null && this.lexical > 0) {
      parts.push(`keyword match (${Math.round(this.lexical * 100)}%)`);
    }
    if (this.semantic !== null && this.semantic > 0) {
      parts.push(`thematic similarity (${Math.round(this.semantic * 100)}%)`);
    }
    return parts.length > 0 ? `Matched via: ${parts.join(', ')}` : 'No match details';
  }
}
```

---

### 3.4 Domain Services

#### RelevanceCalculator

```typescript
interface RelevanceCalculator {
  /**
   * Calculates the fused relevance score from multiple search signals
   */
  calculateFusedScore(
    lexicalResults: ScoredItem[],
    semanticResults: ScoredItem[],
    referenceResults: ScoredItem[],
    config: FusionConfig
  ): FusedResult[];

  /**
   * Applies Reciprocal Rank Fusion algorithm
   */
  applyRRF(
    rankedLists: Map<string, ScoredItem[]>,
    weights: Map<string, number>,
    k: number
  ): FusedResult[];

  /**
   * Normalizes scores to 0-1 range
   */
  normalizeScores(scores: number[], method: 'minmax' | 'percentile'): number[];
}
```

#### TextNormalizer

```typescript
interface TextNormalizer {
  /**
   * Normalizes German text for search
   * - Lowercases
   * - Converts umlauts (ae, oe, ue)
   * - Handles eszett (ss)
   * - Removes punctuation
   */
  normalize(text: string): string;

  /**
   * Extracts searchable tokens from text
   */
  tokenize(text: string): string[];

  /**
   * Applies German stemming (Snowball algorithm)
   */
  stem(word: string): string;

  /**
   * Handles German compound word splitting
   */
  decompound(word: string): string[];
}
```

#### BibleReferenceParser

```typescript
interface BibleReferenceParser {
  /**
   * Parses various German Bible reference formats
   * - "Joh 3,16"
   * - "1. Mose 1:1"
   * - "Psalm 23"
   * - "Offb 21,1-4"
   */
  parse(text: string): BibleReference[];

  /**
   * Validates if a string looks like a Bible reference
   */
  isPossibleReference(text: string): boolean;

  /**
   * Normalizes book names to canonical form
   */
  normalizeBookName(name: string): string;

  /**
   * Gets all valid aliases for a book
   */
  getBookAliases(canonicalName: string): string[];
}
```

---

## 4. Domain Events

### 4.1 Event Catalog

#### Hymnal Context Events

```typescript
// Raised when a hymnal XML file has been successfully imported
interface HymnalImported {
  readonly eventType: 'HymnalImported';
  readonly hymnalId: string;
  readonly hymnalName: string;
  readonly abbreviation: string;
  readonly songCount: number;
  readonly stanzaCount: number;
  readonly timestamp: Timestamp;
  readonly sourceFile: string;
  readonly schemaVersion: string;
}

// Raised when embeddings have been generated for a hymnal
interface HymnalIndexed {
  readonly eventType: 'HymnalIndexed';
  readonly hymnalId: string;
  readonly embeddingsGenerated: number;
  readonly modelVersion: string;
  readonly indexVersion: string;
  readonly durationMs: number;
  readonly timestamp: Timestamp;
}

// Raised when a single song's embedding is updated
interface SongEmbeddingUpdated {
  readonly eventType: 'SongEmbeddingUpdated';
  readonly hymnalId: string;
  readonly songNumber: string;
  readonly stanzaNumbers: number[];
  readonly modelVersion: string;
  readonly timestamp: Timestamp;
}

// Raised when a hymnal is removed from the system
interface HymnalRemoved {
  readonly eventType: 'HymnalRemoved';
  readonly hymnalId: string;
  readonly reason: 'user_action' | 'reimport' | 'data_cleanup';
  readonly timestamp: Timestamp;
}
```

#### Scripture Context Events

```typescript
// Raised when the Bible XML has been imported
interface ScriptureImported {
  readonly eventType: 'ScriptureImported';
  readonly translation: string;  // e.g., "Luther1912"
  readonly bookCount: number;
  readonly verseCount: number;
  readonly timestamp: Timestamp;
  readonly sourceFile: string;
}

// Raised when concordance data has been imported
interface ConcordanceImported {
  readonly eventType: 'ConcordanceImported';
  readonly source: string;
  readonly keywordCount: number;
  readonly referenceCount: number;
  readonly timestamp: Timestamp;
}

// Raised when scripture embeddings are generated
interface ScriptureIndexed {
  readonly eventType: 'ScriptureIndexed';
  readonly translation: string;
  readonly embeddingsGenerated: number;
  readonly modelVersion: string;
  readonly durationMs: number;
  readonly timestamp: Timestamp;
}
```

#### Search Context Events

```typescript
// Raised when a search query is executed
interface SearchExecuted {
  readonly eventType: 'SearchExecuted';
  readonly sessionId: string;
  readonly queryText: string;
  readonly queryType: QueryType;
  readonly resultCount: number;
  readonly searchTimeMs: number;
  readonly topScore: number;
  readonly timestamp: Timestamp;
}

// Raised when search results are ranked
interface ResultsRanked {
  readonly eventType: 'ResultsRanked';
  readonly sessionId: string;
  readonly algorithm: 'rrf' | 'weighted_sum';
  readonly lexicalCount: number;
  readonly semanticCount: number;
  readonly referenceCount: number;
  readonly fusedCount: number;
  readonly timestamp: Timestamp;
}

// Raised when a user selects a search result
interface ResultSelected {
  readonly eventType: 'ResultSelected';
  readonly sessionId: string;
  readonly resultId: string;
  readonly hymnRef: string;
  readonly rank: number;
  readonly score: number;
  readonly timestamp: Timestamp;
}

// Raised when search configuration is changed
interface SearchThresholdAdjusted {
  readonly eventType: 'SearchThresholdAdjusted';
  readonly settingName: string;
  readonly oldValue: number;
  readonly newValue: number;
  readonly userId: string | null;
  readonly timestamp: Timestamp;
}
```

#### Export Context Events

```typescript
// Raised when an export is requested
interface ExportRequested {
  readonly eventType: 'ExportRequested';
  readonly jobId: string;
  readonly listType: string;
  readonly format: string;
  readonly scopeDescription: string;
  readonly estimatedRows: number;
  readonly timestamp: Timestamp;
}

// Raised during export processing for progress tracking
interface ExportProgressUpdated {
  readonly eventType: 'ExportProgressUpdated';
  readonly jobId: string;
  readonly phase: string;
  readonly rowsProcessed: number;
  readonly totalRows: number;
  readonly percentComplete: number;
  readonly timestamp: Timestamp;
}

// Raised when export completes successfully
interface ExportCompleted {
  readonly eventType: 'ExportCompleted';
  readonly jobId: string;
  readonly filename: string;
  readonly format: string;
  readonly fileSize: number;
  readonly rowCount: number;
  readonly durationMs: number;
  readonly timestamp: Timestamp;
}

// Raised when export fails
interface ExportFailed {
  readonly eventType: 'ExportFailed';
  readonly jobId: string;
  readonly reason: string;
  readonly phase: string;
  readonly rowsProcessedBeforeFailure: number;
  readonly timestamp: Timestamp;
}
```

#### Configuration Context Events

```typescript
// Raised when user settings are updated
interface SettingsUpdated {
  readonly eventType: 'SettingsUpdated';
  readonly settingKey: string;
  readonly oldValue: unknown;
  readonly newValue: unknown;
  readonly userId: string | null;
  readonly timestamp: Timestamp;
}

// Raised when the application is reset to defaults
interface SettingsReset {
  readonly eventType: 'SettingsReset';
  readonly scope: 'all' | 'search' | 'display' | 'export';
  readonly timestamp: Timestamp;
}
```

### 4.2 Event Flow Diagrams

#### Import Flow

```
[XML File Selected]
        |
        v
+-------+-------+
|  ACL Parser   |  (Anti-Corruption Layer)
+-------+-------+
        |
        v
[Domain Entities Created]
        |
        +---> HymnalImported / ScriptureImported / ConcordanceImported
        |
        v
+-------+-------+
| Embedding     |
| Generator     |
+-------+-------+
        |
        v
[Embeddings Stored]
        |
        +---> HymnalIndexed / ScriptureIndexed
        |
        v
+-------+-------+
|  HNSW Index   |
|  Builder      |
+-------+-------+
        |
        v
[Index Ready]
        |
        +---> IndexRebuilt (internal event)
```

#### Search Flow

```
[User Query]
        |
        v
+-------+-------+
| Query Analyzer|
+-------+-------+
        |
        +---> SearchExecuted (with query metadata)
        |
        +-----------+-----------+
        |           |           |
        v           v           v
   [BM25]     [Vector]    [Reference]
   Search      Search       Lookup
        |           |           |
        +-----------+-----------+
                    |
                    v
           +--------+--------+
           |  Score Fusion   |
           +--------+--------+
                    |
                    +---> ResultsRanked
                    |
                    v
              [Final Results]
                    |
                    +---> (user interacts)
                    |
                    +---> ResultSelected (on click)
```

---

## 5. Anti-Corruption Layers

### 5.1 XML Import Adapters

The system must import data from multiple XML schema formats. Each format has a dedicated adapter that transforms to the canonical domain model.

#### Adapter Interface

```typescript
interface XMLImportAdapter<TSource, TDomain> {
  /**
   * Schema identifier this adapter handles
   */
  readonly schemaId: string;

  /**
   * Supported file patterns (e.g., "Gesangbuch*.xml")
   */
  readonly filePatterns: string[];

  /**
   * Validates that XML matches expected schema
   */
  validateSchema(xml: Document): ValidationResult;

  /**
   * Transforms source XML to domain entities
   */
  transform(xml: Document): AsyncGenerator<TDomain>;

  /**
   * Extracts metadata without full parsing
   */
  extractMetadata(xml: Document): SourceMetadata;
}
```

#### Hymnal XML Adapter (Gesangbuch Schema)

```typescript
class GesangbuchXMLAdapter implements XMLImportAdapter<GesangbuchXML, Song[]> {
  readonly schemaId = 'gesangbuch-v1';
  readonly filePatterns = ['Gesangbuch*.xml', 'Liederschatz*.xml'];

  /**
   * Schema structure:
   * <LIEDERBUCH>
   *   <THEME NAME="Advent">
   *     <SONG NUMBER="1" MELODY="...">
   *       <VERS NUMBER="1">Text of verse 1</VERS>
   *       <VERS NUMBER="2">Text of verse 2</VERS>
   *     </SONG>
   *   </THEME>
   * </LIEDERBUCH>
   */

  validateSchema(xml: Document): ValidationResult {
    const root = xml.documentElement;

    if (root.tagName !== 'LIEDERBUCH') {
      return { valid: false, errors: ['Root element must be LIEDERBUCH'] };
    }

    const themes = root.getElementsByTagName('THEME');
    if (themes.length === 0) {
      return { valid: false, errors: ['No THEME elements found'] };
    }

    // Validate required attributes and structure
    const errors: string[] = [];
    for (const theme of Array.from(themes)) {
      if (!theme.getAttribute('NAME')) {
        errors.push('THEME missing NAME attribute');
      }

      const songs = theme.getElementsByTagName('SONG');
      for (const song of Array.from(songs)) {
        if (!song.getAttribute('NUMBER')) {
          errors.push('SONG missing NUMBER attribute');
        }
      }
    }

    return { valid: errors.length === 0, errors };
  }

  async *transform(xml: Document): AsyncGenerator<Song> {
    const themes = xml.getElementsByTagName('THEME');

    for (const themeEl of Array.from(themes)) {
      const themeName = themeEl.getAttribute('NAME') || 'Unknown';
      const songs = themeEl.getElementsByTagName('SONG');

      for (const songEl of Array.from(songs)) {
        yield this.transformSong(songEl, themeName);
      }
    }
  }

  private transformSong(songEl: Element, themeName: string): Song {
    const number = SongNumber.parse(songEl.getAttribute('NUMBER') || '0');
    const melody = songEl.getAttribute('MELODY');

    const stanzas: Stanza[] = [];
    const versElements = songEl.getElementsByTagName('VERS');

    for (const versEl of Array.from(versElements)) {
      const versNumber = parseInt(versEl.getAttribute('NUMBER') || '1', 10);
      const text = this.sanitizeText(versEl.textContent || '');

      stanzas.push({
        number: versNumber,
        text: TextContent.create(text, 'de'),
        embedding: null  // Will be generated later
      });
    }

    // Extract first line from first stanza
    const firstLine = this.extractFirstLine(stanzas[0]?.text.original || '');

    return {
      id: SongId.generate(),
      number,
      title: firstLine,  // Many hymnals don't have explicit titles
      firstLine,
      author: null,
      melodyRef: melody ? MelodyReference.parse(melody) : null,
      themeRefs: [ThemeReference.create(themeName)],
      stanzas
    };
  }

  private sanitizeText(text: string): string {
    return text
      .replace(/\s+/g, ' ')  // Normalize whitespace
      .trim();
  }

  private extractFirstLine(text: string): string {
    // Take first sentence or line, max 80 chars
    const firstSentence = text.split(/[.!?]/)[0];
    return firstSentence.length > 80
      ? firstSentence.substring(0, 77) + '...'
      : firstSentence;
  }
}
```

#### Bible XML Adapter (Luther1912 Schema)

```typescript
class Luther1912XMLAdapter implements XMLImportAdapter<Luther1912XML, BibleBook[]> {
  readonly schemaId = 'luther1912-v1';
  readonly filePatterns = ['Luther1912.xml'];

  /**
   * Schema structure:
   * <XMLBIBLE>
   *   <BIBLEBOOK bnumber="1" bname="1. Mose">
   *     <CHAPTER cnumber="1">
   *       <VERS vnumber="1">Am Anfang schuf Gott...</VERS>
   *     </CHAPTER>
   *   </BIBLEBOOK>
   * </XMLBIBLE>
   */

  async *transform(xml: Document): AsyncGenerator<BibleBook> {
    const books = xml.getElementsByTagName('BIBLEBOOK');

    for (const bookEl of Array.from(books)) {
      yield this.transformBook(bookEl);
    }
  }

  private transformBook(bookEl: Element): BibleBook {
    const bookNumber = parseInt(bookEl.getAttribute('bnumber') || '0', 10);
    const bookName = bookEl.getAttribute('bname') || '';

    const chapters: Chapter[] = [];
    const chapterElements = bookEl.getElementsByTagName('CHAPTER');

    for (const chapterEl of Array.from(chapterElements)) {
      const chapterNumber = parseInt(chapterEl.getAttribute('cnumber') || '0', 10);

      const verses: BibleVerse[] = [];
      const versElements = chapterEl.getElementsByTagName('VERS');

      for (const versEl of Array.from(versElements)) {
        const verseNumber = parseInt(versEl.getAttribute('vnumber') || '0', 10);
        const text = versEl.textContent || '';

        verses.push({
          number: verseNumber,
          text: TextContent.create(text, 'de'),
          embedding: null
        });
      }

      chapters.push({
        id: ChapterId.create(bookNumber, chapterNumber),
        number: chapterNumber,
        verses
      });
    }

    return {
      id: BookId.create(bookNumber),
      name: bookName,
      abbreviation: this.getAbbreviation(bookName),
      testament: bookNumber <= 39 ? 'old' : 'new',
      canonicalOrder: bookNumber,
      chapters
    };
  }

  private getAbbreviation(bookName: string): string {
    const abbreviations: Record<string, string> = {
      '1. Mose': '1Mo', '2. Mose': '2Mo', '3. Mose': '3Mo',
      '4. Mose': '4Mo', '5. Mose': '5Mo', 'Josua': 'Jos',
      // ... complete mapping
      'Offenbarung': 'Offb'
    };
    return abbreviations[bookName] || bookName.substring(0, 3);
  }
}
```

#### Concordance XML Adapter (KOK Schema)

```typescript
class KOKConcordanceAdapter implements XMLImportAdapter<KOKXML, ConcordanceEntry[]> {
  readonly schemaId = 'kok-v1';
  readonly filePatterns = ['Luther1912-KOK.xml', '*-KOK.xml'];

  /**
   * Schema structure:
   * <items>
   *   <item>
   *     <description>Strong's number and definition</description>
   *     <title>Hebrew/Greek word</title>
   *     <link>Reference information</link>
   *   </item>
   * </items>
   */

  async *transform(xml: Document): AsyncGenerator<ConcordanceEntry> {
    const items = xml.getElementsByTagName('item');

    for (const itemEl of Array.from(items)) {
      const entry = this.transformItem(itemEl);
      if (entry) {
        yield entry;
      }
    }
  }

  private transformItem(itemEl: Element): ConcordanceEntry | null {
    const description = itemEl.getElementsByTagName('description')[0]?.textContent;
    const title = itemEl.getElementsByTagName('title')[0]?.textContent;

    if (!description || !title) return null;

    const strongNumber = this.extractStrongNumber(description);
    const germanWord = this.extractGermanWord(title);
    const references = this.extractReferences(description);

    return {
      id: EntryId.generate(),
      keyword: Keyword.create({
        term: germanWord,
        hebrewStrong: strongNumber.startsWith('H') ? strongNumber : null,
        greekStrong: strongNumber.startsWith('G') ? strongNumber : null
      }),
      category: this.categorize(germanWord),
      totalOccurrences: references.length,
      description: this.cleanDescription(description),
      references
    };
  }
}
```

### 5.2 Canonical Model Transformation

```typescript
/**
 * Central transformation service that orchestrates adapters
 * and ensures all data conforms to the canonical domain model
 */
class CanonicalModelTransformer {
  constructor(
    private adapters: Map<string, XMLImportAdapter<unknown, unknown>>,
    private eventPublisher: DomainEventPublisher
  ) {}

  async importFile(file: File): Promise<ImportResult> {
    // 1. Detect schema
    const xml = await this.parseXML(file);
    const adapter = this.detectAdapter(xml, file.name);

    if (!adapter) {
      throw new UnsupportedSchemaError(file.name);
    }

    // 2. Validate schema
    const validation = adapter.validateSchema(xml);
    if (!validation.valid) {
      throw new SchemaValidationError(validation.errors);
    }

    // 3. Extract metadata
    const metadata = adapter.extractMetadata(xml);

    // 4. Transform to domain entities
    const entities: unknown[] = [];
    for await (const entity of adapter.transform(xml)) {
      entities.push(entity);
    }

    // 5. Publish domain event
    this.publishImportEvent(adapter.schemaId, metadata, entities.length);

    return {
      schemaId: adapter.schemaId,
      metadata,
      entityCount: entities.length,
      entities
    };
  }

  private detectAdapter(xml: Document, filename: string): XMLImportAdapter<unknown, unknown> | null {
    for (const [_, adapter] of this.adapters) {
      // Check file pattern match
      const matchesPattern = adapter.filePatterns.some(pattern =>
        this.matchesGlob(filename, pattern)
      );

      if (matchesPattern) {
        // Verify schema validates
        const validation = adapter.validateSchema(xml);
        if (validation.valid) {
          return adapter;
        }
      }
    }
    return null;
  }
}
```

---

## 6. CQRS Implementation

### 6.1 Command Model (Write Side)

The write model uses normalized entities optimized for data integrity and updates.

#### Commands

```typescript
// Import commands
interface ImportHymnalCommand {
  readonly type: 'ImportHymnal';
  readonly file: File;
  readonly hymnalAbbreviation: string;
  readonly replaceExisting: boolean;
}

interface ImportScriptureCommand {
  readonly type: 'ImportScripture';
  readonly file: File;
  readonly translation: string;
}

interface ImportConcordanceCommand {
  readonly type: 'ImportConcordance';
  readonly file: File;
  readonly source: string;
}

// Index commands
interface RebuildVectorIndexCommand {
  readonly type: 'RebuildVectorIndex';
  readonly scope: 'all' | 'hymns' | 'verses' | 'concordance';
  readonly force: boolean;
}

interface UpdateEmbeddingsCommand {
  readonly type: 'UpdateEmbeddings';
  readonly entityIds: string[];
  readonly modelVersion: string;
}

// Configuration commands
interface UpdateSettingsCommand {
  readonly type: 'UpdateSettings';
  readonly settings: Partial<UserSettings>;
}
```

#### Command Handlers

```typescript
class ImportHymnalHandler implements CommandHandler<ImportHymnalCommand> {
  constructor(
    private transformer: CanonicalModelTransformer,
    private hymnalRepo: HymnalRepository,
    private embeddingService: EmbeddingPort,
    private eventPublisher: DomainEventPublisher
  ) {}

  async handle(command: ImportHymnalCommand): Promise<void> {
    // 1. Transform XML to domain entities
    const result = await this.transformer.importFile(command.file);

    // 2. Create or update hymnal
    let hymnal = await this.hymnalRepo.findByAbbreviation(command.hymnalAbbreviation);

    if (hymnal && !command.replaceExisting) {
      throw new HymnalAlreadyExistsError(command.hymnalAbbreviation);
    }

    hymnal = Hymnal.create({
      abbreviation: command.hymnalAbbreviation,
      name: result.metadata.name,
      songs: result.entities as Song[]
    });

    // 3. Persist hymnal
    await this.hymnalRepo.save(hymnal);

    // 4. Generate embeddings (async, in Web Worker)
    this.scheduleEmbeddingGeneration(hymnal);

    // 5. Publish event
    this.eventPublisher.publish({
      eventType: 'HymnalImported',
      hymnalId: hymnal.id,
      hymnalName: hymnal.name,
      abbreviation: command.hymnalAbbreviation,
      songCount: hymnal.songs.length,
      stanzaCount: hymnal.songs.reduce((sum, s) => sum + s.stanzas.length, 0),
      timestamp: Timestamp.now(),
      sourceFile: command.file.name,
      schemaVersion: result.schemaId
    });
  }
}
```

### 6.2 Query Model (Read Side)

The read model uses denormalized projections optimized for fast search and display.

#### Read Model Schemas

```typescript
// Denormalized for search
interface HymnSearchDocument {
  id: string;
  hymnalId: string;
  hymnalAbbrev: string;
  songNumber: string;
  title: string;
  firstLine: string;
  fullText: string;                // All stanzas concatenated
  stanzaTexts: string[];           // Individual stanza texts
  themes: string[];
  author: string | null;
  embedding: Float32Array;         // Aggregated embedding
  stanzaEmbeddings: Float32Array[]; // Per-stanza embeddings
}

// Denormalized for display
interface HymnDisplayModel {
  id: string;
  hymnal: {
    abbreviation: string;
    name: string;
  };
  number: string;
  title: string;
  author: string | null;
  melody: string | null;
  themes: string[];
  stanzas: {
    number: number;
    lines: string[];
  }[];
  relatedVerses: BibleReference[];
}

// Denormalized for Bible lookup
interface VerseConcordanceModel {
  verseId: string;
  reference: string;              // "Joh 3,16"
  book: string;
  chapter: number;
  verse: number;
  text: string;
  relatedHymns: {
    hymnRef: string;
    title: string;
    matchType: string;
    relevance: number;
  }[];
  keywords: string[];
}
```

#### Projections (Event Handlers)

```typescript
class SearchProjection {
  constructor(
    private searchStore: SearchDocumentStore,
    private vectorIndex: VectorIndexPort
  ) {}

  // Update search index when hymnal is imported
  @OnEvent('HymnalImported')
  async handleHymnalImported(event: HymnalImported): Promise<void> {
    // Fetch the newly imported hymnal
    const hymnal = await this.hymnalRepo.findById(event.hymnalId);
    if (!hymnal) return;

    // Create search documents for each song
    for (const song of hymnal.songs) {
      const searchDoc = this.createSearchDocument(hymnal, song);
      await this.searchStore.upsert(searchDoc);
    }
  }

  // Update vector index when embeddings are ready
  @OnEvent('HymnalIndexed')
  async handleHymnalIndexed(event: HymnalIndexed): Promise<void> {
    // Rebuild HNSW index with new embeddings
    await this.vectorIndex.rebuild();
  }

  private createSearchDocument(hymnal: Hymnal, song: Song): HymnSearchDocument {
    return {
      id: song.id,
      hymnalId: hymnal.id,
      hymnalAbbrev: hymnal.abbreviation,
      songNumber: song.number.toString(),
      title: song.title,
      firstLine: song.firstLine,
      fullText: song.stanzas.map(s => s.text.original).join(' '),
      stanzaTexts: song.stanzas.map(s => s.text.original),
      themes: song.themeRefs.map(t => t.name),
      author: song.author?.name || null,
      embedding: this.aggregateEmbeddings(song.stanzas),
      stanzaEmbeddings: song.stanzas.map(s => s.embedding).filter(Boolean)
    };
  }
}
```

### 6.3 Event Store

For supporting undo/redo and audit trail, a lightweight event store is maintained.

```typescript
interface EventStore {
  /**
   * Appends an event to the store
   */
  append(event: DomainEvent): Promise<void>;

  /**
   * Gets events for an aggregate
   */
  getEvents(aggregateId: string, afterVersion?: number): Promise<DomainEvent[]>;

  /**
   * Gets recent events across all aggregates
   */
  getRecentEvents(limit: number): Promise<DomainEvent[]>;

  /**
   * Gets events by type
   */
  getEventsByType(eventType: string, since?: Timestamp): Promise<DomainEvent[]>;
}

class IndexedDBEventStore implements EventStore {
  private readonly storeName = 'domain_events';

  async append(event: DomainEvent): Promise<void> {
    const record: EventRecord = {
      id: generateEventId(),
      type: event.eventType,
      aggregateId: this.extractAggregateId(event),
      data: event,
      timestamp: Date.now(),
      version: await this.getNextVersion(this.extractAggregateId(event))
    };

    await this.db.put(this.storeName, record);
  }

  // Used for rebuilding projections
  async replayEvents(
    handler: (event: DomainEvent) => Promise<void>,
    filter?: EventFilter
  ): Promise<void> {
    const events = await this.getAllEvents(filter);

    for (const event of events) {
      await handler(event.data);
    }
  }
}
```

---

## 7. Hexagonal Architecture Ports

### 7.1 Port Definitions

#### EmbeddingPort

```typescript
/**
 * Port for generating and managing text embeddings
 * Primary adapter: TransformersJsEmbeddingAdapter
 * Fallback adapter: ONNXEmbeddingAdapter
 */
interface EmbeddingPort {
  /**
   * Initializes the embedding model
   * May download model files on first call
   */
  initialize(options?: EmbeddingInitOptions): Promise<void>;

  /**
   * Generates embedding for a single text
   */
  generateEmbedding(text: string): Promise<Float32Array>;

  /**
   * Generates embeddings for multiple texts efficiently
   */
  generateBatch(texts: string[], onProgress?: ProgressCallback): Promise<Float32Array[]>;

  /**
   * Computes cosine similarity between two embeddings
   */
  computeSimilarity(a: Float32Array, b: Float32Array): number;

  /**
   * Returns model information
   */
  getModelInfo(): EmbeddingModelInfo;

  /**
   * Checks if model is loaded and ready
   */
  isReady(): boolean;
}

interface EmbeddingInitOptions {
  modelName?: string;
  quantized?: boolean;
  onProgress?: (progress: number, status: string) => void;
}

interface EmbeddingModelInfo {
  name: string;
  dimension: number;
  version: string;
  quantized: boolean;
  sizeBytes: number;
}
```

#### VectorIndexPort

```typescript
/**
 * Port for vector similarity search using HNSW index
 * Primary adapter: HNSWLibWasmAdapter
 * Fallback adapter: LinearSearchAdapter (for small datasets)
 */
interface VectorIndexPort {
  /**
   * Initializes the index with configuration
   */
  initialize(config: VectorIndexConfig): Promise<void>;

  /**
   * Adds a vector to the index
   */
  add(id: string, vector: Float32Array): Promise<void>;

  /**
   * Adds multiple vectors efficiently
   */
  addBatch(items: { id: string; vector: Float32Array }[]): Promise<void>;

  /**
   * Searches for k nearest neighbors
   */
  search(query: Float32Array, k: number): Promise<VectorSearchResult[]>;

  /**
   * Searches with minimum similarity threshold
   */
  searchWithThreshold(
    query: Float32Array,
    k: number,
    minSimilarity: number
  ): Promise<VectorSearchResult[]>;

  /**
   * Removes a vector from the index
   */
  remove(id: string): Promise<boolean>;

  /**
   * Rebuilds the entire index
   */
  rebuild(): Promise<void>;

  /**
   * Serializes index for persistence
   */
  serialize(): Promise<ArrayBuffer>;

  /**
   * Loads index from serialized form
   */
  deserialize(data: ArrayBuffer): Promise<void>;

  /**
   * Returns index statistics
   */
  getStats(): VectorIndexStats;
}

interface VectorIndexConfig {
  dimension: number;
  metric: 'cosine' | 'euclidean' | 'dot';
  maxElements: number;
  M: number;              // HNSW parameter: connections per layer
  efConstruction: number; // HNSW parameter: build quality
  efSearch: number;       // HNSW parameter: search quality
}

interface VectorSearchResult {
  id: string;
  score: number;      // Similarity score (0-1 for cosine)
  distance: number;   // Raw distance metric
}
```

#### StoragePort

```typescript
/**
 * Port for persistent data storage
 * Primary adapter: IndexedDBStorageAdapter
 * Fallback adapter: InMemoryStorageAdapter (for tests)
 */
interface StoragePort {
  /**
   * Initializes storage with schema
   */
  initialize(schema: StorageSchema): Promise<void>;

  /**
   * Stores an entity
   */
  put<T>(store: string, entity: T): Promise<void>;

  /**
   * Retrieves an entity by key
   */
  get<T>(store: string, key: string): Promise<T | null>;

  /**
   * Retrieves multiple entities
   */
  getMany<T>(store: string, keys: string[]): Promise<T[]>;

  /**
   * Queries entities by index
   */
  query<T>(store: string, query: StorageQuery): Promise<T[]>;

  /**
   * Deletes an entity
   */
  delete(store: string, key: string): Promise<boolean>;

  /**
   * Clears all data in a store
   */
  clear(store: string): Promise<void>;

  /**
   * Gets storage usage statistics
   */
  getQuota(): Promise<StorageQuotaInfo>;

  /**
   * Requests persistent storage
   */
  requestPersistence(): Promise<boolean>;
}

interface StorageQuery {
  index?: string;
  range?: IDBKeyRange;
  limit?: number;
  offset?: number;
  direction?: 'next' | 'prev';
}
```

#### ExportPort

```typescript
/**
 * Port for generating export files
 * Adapters: CSVExportAdapter, ExcelExportAdapter, HTMLExportAdapter, PDFExportAdapter
 */
interface ExportPort {
  /**
   * Generates export file from data stream
   */
  generate(
    dataStream: AsyncGenerator<ExportRow[]>,
    options: ExportOptions,
    metadata: ExportMetadata
  ): Promise<ExportOutput>;

  /**
   * Gets supported format
   */
  getFormat(): ExportFormat;

  /**
   * Gets MIME type for the format
   */
  getMimeType(): string;

  /**
   * Gets file extension
   */
  getFileExtension(): string;

  /**
   * Estimates output size
   */
  estimateSize(rowCount: number): number;
}

interface ExportOutput {
  data: Blob | ArrayBuffer | string;
  mimeType: string;
  filename: string;
  size: number;
}
```

#### SearchPort

```typescript
/**
 * Port for text search operations
 * Adapter: BM25SearchAdapter
 */
interface SearchPort {
  /**
   * Builds search index from documents
   */
  buildIndex(documents: SearchableDocument[]): Promise<void>;

  /**
   * Searches for documents matching query terms
   */
  search(terms: string[], limit: number): Promise<LexicalSearchResult[]>;

  /**
   * Searches with phrase matching
   */
  searchPhrase(phrase: string, limit: number): Promise<LexicalSearchResult[]>;

  /**
   * Updates a document in the index
   */
  updateDocument(document: SearchableDocument): Promise<void>;

  /**
   * Removes a document from the index
   */
  removeDocument(id: string): Promise<void>;

  /**
   * Gets index statistics
   */
  getStats(): SearchIndexStats;
}

interface SearchableDocument {
  id: string;
  text: string;
  fields?: Record<string, string>;  // Additional searchable fields
  boost?: number;                    // Document-level boost
}

interface LexicalSearchResult {
  id: string;
  score: number;
  matchedTerms: string[];
  termFrequencies: Record<string, number>;
}
```

### 7.2 Adapter Catalog

| Port | Primary Adapter | Fallback Adapter | Technology |
|------|----------------|------------------|------------|
| EmbeddingPort | TransformersJsEmbeddingAdapter | ONNXEmbeddingAdapter | Transformers.js, ONNX Runtime Web |
| VectorIndexPort | HNSWLibWasmAdapter | VectraAdapter | hnswlib-wasm, Vectra |
| StoragePort | IndexedDBStorageAdapter | InMemoryStorageAdapter | IndexedDB, Map |
| ExportPort (CSV) | CSVExportAdapter | - | Native JS |
| ExportPort (Excel) | SheetJSExportAdapter | - | SheetJS (xlsx) |
| ExportPort (HTML) | HTMLExportAdapter | - | Native JS |
| ExportPort (PDF) | JsPDFExportAdapter | - | jsPDF |
| SearchPort | BM25SearchAdapter | SimpleSearchAdapter | Custom BM25 |

---

## 8. Repository Interfaces

### Base Repository Interface

```typescript
interface Repository<T, TId> {
  findById(id: TId): Promise<T | null>;
  findAll(): Promise<T[]>;
  save(entity: T): Promise<void>;
  delete(id: TId): Promise<boolean>;
  exists(id: TId): Promise<boolean>;
  count(): Promise<number>;
}
```

### Specialized Repositories

```typescript
interface HymnalRepository extends Repository<Hymnal, HymnalId> {
  findByAbbreviation(abbrev: string): Promise<Hymnal | null>;
  getSongsByHymnal(hymnalId: HymnalId): Promise<Song[]>;
  findSongByNumber(hymnalId: HymnalId, number: SongNumber): Promise<Song | null>;
  searchSongsByTitle(query: string, limit: number): Promise<Song[]>;
  getSongWithEmbedding(songId: SongId): Promise<SongWithEmbedding | null>;
}

interface ScriptureRepository extends Repository<BibleBook, BookId> {
  findBookByAbbreviation(abbrev: string): Promise<BibleBook | null>;
  findBookByName(name: string): Promise<BibleBook | null>;
  getVerse(book: string, chapter: number, verse: number): Promise<BibleVerse | null>;
  getVerseRange(book: string, chapter: number, start: number, end: number): Promise<BibleVerse[]>;
  getChapter(book: string, chapter: number): Promise<Chapter | null>;
  searchVerses(query: string, limit: number): Promise<BibleVerse[]>;
}

interface ConcordanceRepository extends Repository<ConcordanceEntry, EntryId> {
  findByKeyword(keyword: string): Promise<ConcordanceEntry | null>;
  findByCategory(category: KeywordCategory): Promise<ConcordanceEntry[]>;
  findByVerseReference(ref: BibleReference): Promise<ConcordanceEntry[]>;
  findHymnsByVerse(book: string, chapter: number, verse: number): Promise<HymnReference[]>;
  findVersesByHymn(hymnId: HymnId): Promise<BibleReference[]>;
  searchKeywords(query: string, limit: number): Promise<ConcordanceEntry[]>;
  getAllCategories(): Promise<KeywordCategory[]>;
}

interface SearchSessionRepository extends Repository<SearchSession, SessionId> {
  findRecent(limit: number): Promise<SearchSession[]>;
  findByQuery(queryText: string): Promise<SearchSession[]>;
  getSessionWithResults(sessionId: SessionId): Promise<SearchSession | null>;
  clearOldSessions(olderThan: Timestamp): Promise<number>;
}

interface ExportJobRepository extends Repository<ExportJob, JobId> {
  findPending(): Promise<ExportJob[]>;
  findRecent(limit: number): Promise<ExportJob[]>;
  updateProgress(jobId: JobId, progress: ExportProgress): Promise<void>;
  markCompleted(jobId: JobId, output: ExportOutput): Promise<void>;
  markFailed(jobId: JobId, reason: string): Promise<void>;
}

interface SettingsRepository {
  get<T>(key: string): Promise<T | null>;
  set<T>(key: string, value: T): Promise<void>;
  getAll(): Promise<UserSettings>;
  reset(scope?: string): Promise<void>;
}
```

---

## 9. Ubiquitous Language Glossary

### German-English Domain Terms

| German Term | English Translation | Domain Meaning |
|------------|---------------------|----------------|
| Liederbuch | Hymnal | A published collection of hymns with specific numbering |
| Gesangbuch | Songbook | Synonym for hymnal, often used for larger collections |
| Liederschatz | Song Treasury | Specific hymnal name (Geistlicher Liederschatz) |
| Lied | Song/Hymn | A complete hymn with title and stanzas |
| Strophe | Stanza/Verse | An individual numbered verse of a hymn |
| Bibelvers | Bible Verse | A single numbered verse from scripture |
| Bibelstelle | Bible Reference | A reference like "Joh 3,16" pointing to a verse |
| Stichwort | Keyword | A theological term used in concordance lookup |
| Konkordanz | Concordance | An index mapping words/verses to hymns |
| Treffer | Match/Hit | A search result item |
| Relevanz | Relevance | The similarity/match quality score |
| Auswahl | Selection | User-selected items for export |
| Auferstehung | Resurrection | Example theological keyword |
| Taufe | Baptism | Example theological keyword |
| Abendmahl | Lord's Supper | Example theological keyword |

### Technical Domain Terms

| Term | Definition |
|------|------------|
| Embedding | A dense vector representation of text for semantic similarity |
| HNSW Index | Hierarchical Navigable Small World graph for fast vector search |
| BM25 | Best Match 25 algorithm for lexical text search |
| RRF | Reciprocal Rank Fusion for combining multiple result lists |
| Strong's Number | Unique identifier for Hebrew/Greek words (e.g., H1234, G5678) |
| Canonical Order | Standard Bible book ordering (1=Genesis, 66=Revelation) |
| Semantic Match | Match based on meaning similarity, not exact words |
| Lexical Match | Match based on exact or stemmed word occurrence |
| Reference Match | Match based on direct Bible verse association |

---

## 10. Module Structure

```
src/
├── domain/                           # Domain Layer (zero dependencies)
│   ├── hymnal/
│   │   ├── entities/
│   │   │   ├── Hymnal.ts            # Aggregate root
│   │   │   └── Song.ts              # Entity
│   │   ├── value-objects/
│   │   │   ├── SongNumber.ts
│   │   │   ├── Stanza.ts
│   │   │   ├── MelodyReference.ts
│   │   │   └── ThemeReference.ts
│   │   ├── events/
│   │   │   ├── HymnalImported.ts
│   │   │   └── HymnalIndexed.ts
│   │   └── HymnalRepository.ts      # Repository interface
│   │
│   ├── scripture/
│   │   ├── entities/
│   │   │   ├── BibleBook.ts         # Aggregate root
│   │   │   └── Chapter.ts           # Entity
│   │   ├── value-objects/
│   │   │   ├── BibleVerse.ts
│   │   │   └── BibleReference.ts
│   │   ├── events/
│   │   │   ├── ScriptureImported.ts
│   │   │   └── ScriptureIndexed.ts
│   │   └── ScriptureRepository.ts
│   │
│   ├── concordance/
│   │   ├── entities/
│   │   │   └── ConcordanceEntry.ts  # Aggregate root
│   │   ├── value-objects/
│   │   │   ├── Keyword.ts
│   │   │   ├── KeywordCategory.ts
│   │   │   └── ConcordanceReference.ts
│   │   ├── events/
│   │   │   └── ConcordanceImported.ts
│   │   └── ConcordanceRepository.ts
│   │
│   ├── search/
│   │   ├── entities/
│   │   │   ├── SearchSession.ts     # Aggregate root
│   │   │   └── SearchResult.ts      # Entity
│   │   ├── value-objects/
│   │   │   ├── SearchQuery.ts
│   │   │   ├── RelevanceScore.ts
│   │   │   └── ScoreBreakdown.ts
│   │   ├── events/
│   │   │   ├── SearchExecuted.ts
│   │   │   └── ResultsRanked.ts
│   │   ├── services/
│   │   │   ├── RelevanceCalculator.ts
│   │   │   ├── TextNormalizer.ts
│   │   │   └── BibleReferenceParser.ts
│   │   └── SearchSessionRepository.ts
│   │
│   ├── export/
│   │   ├── entities/
│   │   │   └── ExportJob.ts         # Aggregate root
│   │   ├── value-objects/
│   │   │   ├── ExportScope.ts
│   │   │   ├── ExportOptions.ts
│   │   │   └── ExportProgress.ts
│   │   ├── events/
│   │   │   ├── ExportRequested.ts
│   │   │   ├── ExportCompleted.ts
│   │   │   └── ExportFailed.ts
│   │   └── ExportJobRepository.ts
│   │
│   ├── configuration/
│   │   ├── value-objects/
│   │   │   ├── UserSettings.ts
│   │   │   └── SearchConfig.ts
│   │   ├── events/
│   │   │   └── SettingsUpdated.ts
│   │   └── SettingsRepository.ts
│   │
│   ├── shared-kernel/
│   │   ├── TextContent.ts
│   │   ├── EmbeddingVector.ts
│   │   ├── Reference.ts
│   │   ├── Timestamp.ts
│   │   └── Identity.ts
│   │
│   └── ports/                        # Port interfaces
│       ├── EmbeddingPort.ts
│       ├── VectorIndexPort.ts
│       ├── StoragePort.ts
│       ├── ExportPort.ts
│       └── SearchPort.ts
│
├── application/                      # Application Layer
│   ├── commands/
│   │   ├── ImportHymnalCommand.ts
│   │   ├── ImportScriptureCommand.ts
│   │   ├── RebuildVectorIndexCommand.ts
│   │   └── UpdateSettingsCommand.ts
│   │
│   ├── queries/
│   │   ├── SearchHymnsQuery.ts
│   │   ├── GetHymnByReferenceQuery.ts
│   │   ├── GetVersesByReferenceQuery.ts
│   │   └── GetExportJobStatusQuery.ts
│   │
│   ├── handlers/
│   │   ├── command/
│   │   │   ├── ImportHymnalHandler.ts
│   │   │   ├── ImportScriptureHandler.ts
│   │   │   └── UpdateSettingsHandler.ts
│   │   └── query/
│   │       ├── SearchHymnsHandler.ts
│   │       └── GetHymnHandler.ts
│   │
│   ├── services/
│   │   ├── HymnSearchService.ts
│   │   ├── ImportService.ts
│   │   ├── ExportService.ts
│   │   └── IndexingService.ts
│   │
│   ├── dto/
│   │   ├── SearchQueryDTO.ts
│   │   ├── SearchResultDTO.ts
│   │   ├── HymnDTO.ts
│   │   └── ExportOptionsDTO.ts
│   │
│   └── projections/
│       ├── SearchProjection.ts
│       └── ConcordanceProjection.ts
│
├── infrastructure/                   # Infrastructure Layer
│   ├── adapters/
│   │   ├── embedding/
│   │   │   ├── TransformersJsEmbeddingAdapter.ts
│   │   │   └── ONNXEmbeddingAdapter.ts
│   │   ├── vector-index/
│   │   │   ├── HNSWLibWasmAdapter.ts
│   │   │   └── VectraAdapter.ts
│   │   ├── storage/
│   │   │   ├── IndexedDBStorageAdapter.ts
│   │   │   └── InMemoryStorageAdapter.ts
│   │   ├── export/
│   │   │   ├── CSVExportAdapter.ts
│   │   │   ├── SheetJSExportAdapter.ts
│   │   │   ├── HTMLExportAdapter.ts
│   │   │   └── JsPDFExportAdapter.ts
│   │   └── search/
│   │       └── BM25SearchAdapter.ts
│   │
│   ├── acl/                          # Anti-Corruption Layer
│   │   ├── xml-adapters/
│   │   │   ├── GesangbuchXMLAdapter.ts
│   │   │   ├── Luther1912XMLAdapter.ts
│   │   │   └── KOKConcordanceAdapter.ts
│   │   └── CanonicalModelTransformer.ts
│   │
│   ├── persistence/
│   │   ├── repositories/
│   │   │   ├── IndexedDBHymnalRepository.ts
│   │   │   ├── IndexedDBScriptureRepository.ts
│   │   │   ├── IndexedDBConcordanceRepository.ts
│   │   │   └── LocalStorageSettingsRepository.ts
│   │   └── schemas/
│   │       └── IndexedDBSchema.ts
│   │
│   ├── workers/
│   │   ├── embedding.worker.ts
│   │   ├── xml-parser.worker.ts
│   │   ├── export.worker.ts
│   │   └── index-builder.worker.ts
│   │
│   ├── service-worker/
│   │   └── sw.ts
│   │
│   └── event-store/
│       └── IndexedDBEventStore.ts
│
├── presentation/                     # Presentation Layer
│   ├── components/
│   │   ├── search/
│   │   ├── results/
│   │   ├── hymn-display/
│   │   ├── settings/
│   │   └── export/
│   │
│   ├── state/
│   │   ├── searchStore.ts
│   │   ├── settingsStore.ts
│   │   └── exportStore.ts
│   │
│   ├── hooks/
│   │   ├── useSearch.ts
│   │   ├── useHymn.ts
│   │   └── useExport.ts
│   │
│   └── pages/
│       ├── SearchPage.tsx
│       ├── HymnPage.tsx
│       ├── SettingsPage.tsx
│       └── ExportPage.tsx
│
└── di/                               # Dependency Injection
    ├── container.ts
    └── factories.ts
```

---

## Appendix A: Diagram Notation

This document uses the following diagram conventions:

- **Boxes**: Represent bounded contexts, aggregates, or components
- **Solid arrows (-->)**: Dependencies or data flow
- **Dashed arrows (--->)**: Event publication
- **Double arrows (<-->)**: Bidirectional relationship
- **Hierarchy (indentation)**: Entity/Value Object containment

## Appendix B: Related Documents

- ADR-001: Overall Architecture Pattern
- ADR-002: Embedding and Vector Search Strategy
- ADR-003: Data Persistence Strategy
- ADR-004: Search Algorithm Design
- ADR-005: Export System Architecture
- ADR-006: Frontend Framework Selection
- DESIGN_REVIEW_REPORT.md: Initial assessment

---

*Document maintained by the Architecture Team*
*Last updated: 2026-01-24*
