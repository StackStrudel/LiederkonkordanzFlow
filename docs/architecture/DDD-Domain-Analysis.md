# LiederKonkordanz Domain-Driven Design Analysis

**Version:** 1.0
**Date:** 2026-01-24
**Status:** Draft
**Document Type:** Domain Analysis for ADR References

---

## 1. Executive Summary

This document provides a comprehensive Domain-Driven Design (DDD) analysis of the LiederKonkordanz system - a German hymn concordance tool that matches Bible verses and keywords to hymn verses across multiple hymnbooks using semantic vector search.

The system operates within a clearly defined domain of liturgical research and worship preparation, with well-established German terminology forming the ubiquitous language.

---

## 2. Ubiquitous Language (German Domain Terms)

### 2.1 Core Domain Vocabulary

| German Term | English Translation | Domain Definition |
|-------------|---------------------|-------------------|
| **Lied** | Song/Hymn | A complete hymn with metadata (number, author, melody reference) |
| **Strophe** | Verse/Stanza | A numbered section within a Lied (vnr attribute) |
| **Vers** | Verse | Either a hymn stanza or a Bible verse, context-dependent |
| **Bibelvers** | Bible Verse | A specific verse from Scripture with book/chapter/verse reference |
| **Stichwort** | Keyword | A concordance entry word with associated Bible references |
| **Liederbuch** | Hymnbook | A collection of hymns organized by themes |
| **Konkordanz** | Concordance | An index mapping keywords to their Bible occurrences |
| **Thema** | Theme | A categorical grouping of hymns within a hymnbook |
| **Treffer** | Match/Hit | A search result with relevance score |
| **Relevanz-Score** | Relevance Score | Percentage indicating semantic similarity (0-100%) |
| **Schwellenwert** | Threshold | Minimum score for inclusion in results |

### 2.2 Domain Actions

| German Term | English | Domain Meaning |
|-------------|---------|----------------|
| **Suchen** | Search | Query for matching hymns by Bible verse or keyword |
| **Indexieren** | Index | Process and embed a hymnbook for vector search |
| **Exportieren** | Export | Generate concordance lists in various formats |
| **Importieren** | Import | Add a new hymnbook to the system |
| **Abgleichen** | Match | Compare semantic similarity between texts |

---

## 3. Bounded Contexts

### 3.1 Context Map Overview

```
+------------------+     publishes      +-------------------+
|                  | ----------------> |                   |
|  Hymn Management |                   | Search & Matching |
|    (Lieder)      | <---------------- |   (Suche)         |
|                  |     queries       |                   |
+------------------+                   +-------------------+
        |                                      |
        | references                           | uses
        v                                      v
+------------------+                   +-------------------+
|                  |                   |                   |
| Bible Reference  |                   | Concordance       |
|   (Bibel)        | --------------->  |  (Konkordanz)     |
|                  |    provides       |                   |
+------------------+    keywords       +-------------------+
                                               |
                                               | generates
                                               v
                                       +-------------------+
                                       |                   |
                                       |     Export        |
                                       |   (Ausgabe)       |
                                       |                   |
                                       +-------------------+
```

### 3.2 Bounded Context Details

#### 3.2.1 Hymn Management Context (Liederverwaltung)

**Purpose:** Manages hymnbooks, songs, and their textual content.

**Core Responsibilities:**
- Import and parse XML hymnbook files
- Maintain hymnbook catalog with metadata
- Organize hymns by themes (Themen)
- Store verse text for embedding and search

**Key Aggregates:**
- `Liederbuch` (Hymnbook)
- `Lied` (Song)

**Domain Events:**
- `HymnbookImported`
- `HymnbookIndexed`
- `HymnAdded`
- `HymnUpdated`

---

#### 3.2.2 Bible Reference Context (Bibelreferenz)

**Purpose:** Manages Bible text, structure, and verse references.

**Core Responsibilities:**
- Parse and store Bible text (Luther 1912)
- Provide verse lookup by reference (e.g., "Johannes 3:16")
- Normalize Bible references to standard format
- Support German book names and abbreviations

**Key Aggregates:**
- `Bibel` (Bible)
- `Buch` (Book)

**Domain Events:**
- `BibleLoaded`
- `VerseRetrieved`

**Reference Format:** `mscope="book;chapter;verse"` (e.g., `"43;3;16"` = John 3:16)

---

#### 3.2.3 Concordance Context (Konkordanzkontext)

**Purpose:** Maps keywords (Stichworter) to their Bible occurrences.

**Core Responsibilities:**
- Parse concordance XML structure
- Index keywords with their variations
- Map keywords to Bible verse references
- Support morphological variants (Vater, Vaters, Vatern, Vater)

**Key Aggregates:**
- `Konkordanz` (Concordance)
- `Stichwort` (Keyword Entry)

**Domain Events:**
- `ConcordanceLoaded`
- `KeywordSearched`

**Reference Scope Format:** `mscope="book;chapter;verse"` with book numbers (1-66)

---

#### 3.2.4 Search & Matching Context (Suche und Abgleich)

**Purpose:** Core semantic search and similarity matching engine.

**Core Responsibilities:**
- Generate vector embeddings for hymn verses
- Generate vector embeddings for Bible verses
- Perform semantic similarity search
- Combine word-based and semantic matching
- Score and rank results

**Key Aggregates:**
- `SearchEngine`
- `EmbeddingIndex`

**Domain Events:**
- `SearchPerformed`
- `EmbeddingsGenerated`
- `IndexUpdated`

**Matching Rules:**
1. Exact word matches: Highest score (100%)
2. Morphological matches: High score (90%+)
3. Semantic similarity: Variable (50-89%)
4. Threshold filtering: Default 50%

---

#### 3.2.5 Export Context (Exportkontext)

**Purpose:** Generates concordance lists and exports in various formats.

**Core Responsibilities:**
- Generate List A: Bible Verse -> Hymns mapping
- Generate List B: Keyword -> Hymns mapping
- Export to CSV/Excel with UTF-8 encoding
- Generate searchable offline HTML

**Key Aggregates:**
- `ExportGenerator`
- `ConcordanceList`

**Domain Events:**
- `ListAGenerated`
- `ListBGenerated`
- `ExportCompleted`

---

## 4. Domain Model

### 4.1 Entities

#### 4.1.1 Liederbuch (Hymnbook) - Aggregate Root

```
Liederbuch
├── id: LiederbuchId
├── name: string (e.g., "Geistlicher Liederschatz", "Wolgagesangbuch")
├── sourcePath: FilePath
├── themes: Theme[]
├── songs: Lied[]
├── metadata: LiederbuchMetadata
└── indexStatus: IndexStatus
```

**Invariants:**
- Each Liederbuch has a unique name
- Songs are numbered uniquely within a Liederbuch (snr attribute)
- All verses within a song have unique verse numbers (vnr)

---

#### 4.1.2 Lied (Song) - Entity

```
Lied
├── id: LiedId
├── songNumber: number (snr)
├── info: string (optional - source reference)
├── author: string (sauthor, optional)
├── melody: string (smelod, optional)
├── theme: ThemeReference
├── verses: Strophe[]
└── liederbuchId: LiederbuchId
```

**Invariants:**
- songNumber is unique within a Liederbuch
- Must have at least one verse

---

#### 4.1.3 Bibel (Bible) - Aggregate Root

```
Bibel
├── id: BibelId
├── name: string (e.g., "Luther 1912")
├── language: Language
├── books: BibleBook[]
└── metadata: BibelMetadata
```

---

#### 4.1.4 BibleBook (Buch) - Entity

```
BibleBook
├── id: BookId
├── name: string (bname - e.g., "1. Mose", "Johannes")
├── number: number (bnumber - 1-66)
├── chapters: Chapter[]
└── bibelId: BibelId
```

---

#### 4.1.5 Stichwort (Keyword Entry) - Entity

```
Stichwort
├── id: StichwortId
├── headword: string (main entry - e.g., "ab")
├── pronunciation: string (optional - e.g., "awb")
├── totalCount: number
├── variations: KeywordVariation[]
└── konkordanzId: KonkordanzId
```

---

### 4.2 Value Objects

#### 4.2.1 Strophe (Verse/Stanza)

```
Strophe {
  verseNumber: VerseNumber (vnr - can be numeric "1" or special "c" for chorus)
  text: VerseText
  embedding: VectorEmbedding (optional, computed)
}
```

---

#### 4.2.2 BibelVers (Bible Verse)

```
BibelVers {
  book: BookReference
  chapter: ChapterNumber
  verse: VerseNumber
  text: VerseText
  embedding: VectorEmbedding (optional, computed)
}
```

---

#### 4.2.3 BibelReferenz (Bible Reference)

```
BibelReferenz {
  book: string (e.g., "Johannes")
  chapter: number
  verse: number

  // Factory methods
  static fromString(ref: string): BibelReferenz  // "Johannes 3:16"
  static fromMScope(mscope: string): BibelReferenz  // "43;3;16"
  toString(): string
}
```

---

#### 4.2.4 Treffer (Search Match)

```
Treffer {
  liederbuch: LiederbuchReference
  lied: LiedReference
  strophe: StropheReference
  score: RelevanzScore (0.0 - 1.0)
  matchType: MatchType (EXACT | MORPHOLOGICAL | SEMANTIC)
}
```

---

#### 4.2.5 RelevanzScore (Relevance Score)

```
RelevanzScore {
  value: number (0.0 - 1.0)

  toPercentage(): number
  meetsThreshold(threshold: number): boolean
  static fromPercentage(pct: number): RelevanzScore
}
```

---

#### 4.2.6 VectorEmbedding

```
VectorEmbedding {
  vector: Float32Array
  dimensions: number
  model: EmbeddingModel
  timestamp: Date

  similarity(other: VectorEmbedding): number
}
```

---

#### 4.2.7 Theme (Thema)

```
Theme {
  name: string (tname - e.g., "01. Lob und Dank", "I. Vom Worte Gottes")
  category: ThemeCategory
}
```

---

### 4.3 Aggregate Boundaries

```
+-----------------------------------------------+
|              Liederbuch Aggregate             |
|  +---------------+   +---------------+        |
|  |    Theme      |   |    Theme      |        |
|  +---------------+   +---------------+        |
|         |                  |                  |
|  +------+------+    +------+------+          |
|  |    Lied     |    |    Lied     |          |
|  |  +-------+  |    |  +-------+  |          |
|  |  |Strophe|  |    |  |Strophe|  |          |
|  |  +-------+  |    |  +-------+  |          |
|  +-------------+    +-------------+          |
+-----------------------------------------------+

+-----------------------------------------------+
|              Bibel Aggregate                  |
|  +---------------+   +---------------+        |
|  | BibleBook     |   | BibleBook     |        |
|  |  +-------+    |   |  +-------+    |        |
|  |  |Chapter|    |   |  |Chapter|    |        |
|  |  | +---+ |    |   |  | +---+ |    |        |
|  |  | |Vers| |    |   |  | |Vers| |    |        |
|  |  | +---+ |    |   |  | +---+ |    |        |
|  |  +-------+    |   |  +-------+    |        |
|  +---------------+   +---------------+        |
+-----------------------------------------------+

+-----------------------------------------------+
|           Konkordanz Aggregate                |
|  +------------------+  +------------------+   |
|  |   Stichwort      |  |   Stichwort      |   |
|  |  +-----------+   |  |  +-----------+   |   |
|  |  | Variation |   |  |  | Variation |   |   |
|  |  | [refs]    |   |  |  | [refs]    |   |   |
|  |  +-----------+   |  |  +-----------+   |   |
|  +------------------+  +------------------+   |
+-----------------------------------------------+
```

---

## 5. Domain Events

### 5.1 Event Catalog

| Event | Source Context | Payload | Triggered By |
|-------|---------------|---------|--------------|
| `HymnbookImported` | Hymn Management | liederbuchId, name, songCount | XML Import |
| `HymnbookIndexed` | Search & Matching | liederbuchId, embeddingCount | Index Operation |
| `BibleLoaded` | Bible Reference | bibelId, bookCount, verseCount | System Init |
| `ConcordanceLoaded` | Concordance | konkordanzId, keywordCount | System Init |
| `SearchPerformed` | Search & Matching | query, queryType, resultCount, duration | User Search |
| `ListAGenerated` | Export | format, verseCount, matchCount | Export Request |
| `ListBGenerated` | Export | format, keywordCount, matchCount | Export Request |
| `ExportCompleted` | Export | exportId, format, filePath, size | Export Complete |
| `EmbeddingsGenerated` | Search & Matching | sourceType, count, model | Index Build |

### 5.2 Event Flow Diagrams

#### 5.2.1 Import Flow

```
[User uploads XML]
    --> HymnbookImported
        --> [Parser processes songs]
            --> [Embeddings generated]
                --> HymnbookIndexed
```

#### 5.2.2 Search Flow

```
[User enters query]
    --> [Query parsed]
        --> [Embedding generated]
            --> [Vector search executed]
                --> SearchPerformed
                    --> [Results displayed]
```

#### 5.2.3 Export Flow

```
[User requests List A]
    --> [Full Bible iteration]
        --> [Match each verse to hymns]
            --> ListAGenerated
                --> ExportCompleted
```

---

## 6. Data Flow Architecture

### 6.1 Import Pipeline

```
XML File (Liederbuch)
    │
    ▼
┌─────────────┐
│ XML Parser  │  Extracts THEME/SONG/VERS structure
└─────────────┘
    │
    ▼
┌─────────────┐
│ Domain      │  Creates Lied, Strophe entities
│ Mapper      │  Applies invariant validation
└─────────────┘
    │
    ▼
┌─────────────┐
│ Embedding   │  Generates vector for each Strophe.text
│ Generator   │  Model: configurable (RuVector suggested)
└─────────────┘
    │
    ▼
┌─────────────┐
│ Vector      │  Stores embeddings with metadata
│ Index       │  Enables similarity search
└─────────────┘
```

### 6.2 Search Pipeline

```
User Query (Bible ref OR keyword)
    │
    ▼
┌──────────────┐
│ Query Parser │  Identifies type: BIBLE_REF | KEYWORD | FREE_TEXT
└──────────────┘
    │
    ├─── BIBLE_REF ──────────────────────────────┐
    │                                            │
    │   ┌─────────────┐                          │
    │   │ Bible       │  Retrieves verse text    │
    │   │ Lookup      │                          │
    │   └─────────────┘                          │
    │          │                                 │
    ├─── KEYWORD ───────────────────────────┐    │
    │                                       │    │
    │   ┌─────────────┐                     │    │
    │   │ Concordance │  Retrieves related  │    │
    │   │ Lookup      │  Bible verses       │    │
    │   └─────────────┘                     │    │
    │          │                            │    │
    ▼          ▼                            ▼    ▼
┌─────────────────────────────────────────────────┐
│           Query Embedding Generator              │
│     Generates vector for search query           │
└─────────────────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────────────────┐
│              Vector Search Engine                │
│   1. Semantic similarity (cosine distance)      │
│   2. Word-based boosting (exact matches)        │
│   3. Score normalization and ranking            │
└─────────────────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────────────────┐
│              Result Aggregator                   │
│   Groups by Liederbuch, applies threshold       │
│   Limits to configured max (default: 5)         │
└─────────────────────────────────────────────────┘
    │
    ▼
Treffer[] (Search Results)
```

---

## 7. Domain Rules and Invariants

### 7.1 Scoring Rules

| Rule | Description | Implementation |
|------|-------------|----------------|
| **Exact Word Match** | Identical word tokens receive maximum boost | score = 1.0 |
| **Morphological Match** | Same stem/root with different endings | score = 0.9 - 0.95 |
| **Semantic Similarity** | Vector cosine similarity | score = cosine(q, d) |
| **Compound Score** | Combined matching | score = max(word, semantic) * boost |
| **Threshold Filter** | Exclude low-relevance results | filter if score < threshold |

### 7.2 Matching Algorithm (from PRD)

```
Example: Query "Lamm Gottes"

1. EXACT MATCH (score: 1.0)
   - Finds hymns containing exact phrase "Lamm Gottes"

2. MORPHOLOGICAL (score: 0.9+)
   - Finds "Gotteslamm", "Opferlamm", "Lammes Gottes"

3. SEMANTIC (score: 0.5-0.89)
   - Finds thematically related: "Erlosung", "Blut", "Opfer"
```

### 7.3 Configuration Defaults

| Parameter | Default | Valid Range | Description |
|-----------|---------|-------------|-------------|
| `maxResults` | 5 | 1-50 | Max matches per Liederbuch |
| `showScore` | true | boolean | Display relevance percentage |
| `scoreThreshold` | 0.5 (50%) | 0.0-1.0 | Minimum score for inclusion |

### 7.4 Business Invariants

1. **Unique Song Numbers**: Within a Liederbuch, no two songs may share the same `snr`.

2. **Unique Verse Numbers**: Within a Song, no two verses may share the same `vnr` (except chorus "c" which may repeat).

3. **Valid Bible References**: All `mscope` references must map to valid book/chapter/verse combinations.

4. **Non-Empty Text**: Strophe text and BibelVers text must not be empty strings.

5. **Valid Score Range**: RelevanzScore must be in range [0.0, 1.0].

6. **Threshold Ordering**: Results must be ordered by score descending.

---

## 8. Integration Points

### 8.1 XML Schema Contracts

#### Liederbuch XML Structure
```xml
<XMLSONGBOOK songbookname="Name">
  <INFORMATION>...</INFORMATION>
  <THEME tname="Theme Name">
    <SONG snr="1" info="ref" sauthor="Author" smelod="melody">
      <VERS vnr="1">Verse text...</VERS>
      <VERS vnr="2">Verse text...</VERS>
    </SONG>
  </THEME>
</XMLSONGBOOK>
```

#### Bible XML Structure
```xml
<XMLBIBLE biblename="Luther 1912">
  <INFORMATION>...</INFORMATION>
  <BIBLEBOOK bname="1. Mose" bnumber="1">
    <CHAPTER cnumber="1">
      <VERS vnumber="1">Verse text...</VERS>
    </CHAPTER>
  </BIBLEBOOK>
</XMLBIBLE>
```

#### Concordance XML Structure
```xml
<dictionary type="x-strong">
  <INFORMATION>...</INFORMATION>
  <item id="H1">
    <title>keyword (pronunciation)</title>
    <paragraph>Total count info</paragraph>
    <description>
      <title>Variation, count</title>
      <reflink mscope="book;chapter;verse" />
    </description>
  </item>
</dictionary>
```

### 8.2 API Contracts (Suggested)

```typescript
// Search API
interface SearchRequest {
  query: string;
  type?: 'BIBLE_REF' | 'KEYWORD' | 'FREE_TEXT';
  liederbuecher?: string[];
  maxResults?: number;
  threshold?: number;
}

interface SearchResponse {
  query: string;
  queryType: string;
  totalResults: number;
  results: {
    liederbuch: string;
    matches: Treffer[];
  }[];
  durationMs: number;
}

// Export API
interface ExportRequest {
  listType: 'A' | 'B';
  format: 'CSV' | 'HTML';
  liederbuecher?: string[];
  threshold?: number;
}

interface ExportResponse {
  exportId: string;
  status: 'PENDING' | 'COMPLETE' | 'ERROR';
  downloadUrl?: string;
}
```

---

## 9. Quality Attributes

### 9.1 Performance Requirements (from PRD)

| Operation | Target | Measurement |
|-----------|--------|-------------|
| Live Search | < 500ms | Time to display results |
| Full Export | < 30 seconds | Time to generate complete list |
| Embedding Storage | < 100 MB | Total vector database size |
| Offline HTML | < 10 MB | Per exported list |

### 9.2 Scalability Considerations

- **Hymnbook Count**: System should support 10+ hymnbooks
- **Verse Count**: Estimated 10,000+ hymn verses total
- **Bible Verses**: ~31,000 verses (Luther 1912)
- **Concordance Entries**: Thousands of keywords with variations

---

## 10. Glossary

| Term | Definition |
|------|------------|
| **Aggregate** | A cluster of domain objects treated as a single unit |
| **Aggregate Root** | The entry point entity for an aggregate |
| **Bounded Context** | A logical boundary within which a particular model is defined |
| **Entity** | An object with unique identity that persists over time |
| **Value Object** | An immutable object defined by its attributes, not identity |
| **Domain Event** | A record of something significant that happened in the domain |
| **Ubiquitous Language** | Shared vocabulary between domain experts and developers |
| **Embedding** | A vector representation of text for semantic similarity |
| **Cosine Similarity** | A measure of similarity between two vectors |

---

## 11. References

- **PRD Document**: `/workspaces/codespaces-blank/Requirements/PRD_Liederkonkordanz_V1.md`
- **Sample Hymnbook (Liederschatz)**: `/workspaces/codespaces-blank/resources/Liederschatz.xml`
- **Sample Hymnbook (Gesangbuch)**: `/workspaces/codespaces-blank/resources/Gesangbuch.xml`
- **Bible (Luther 1912)**: `/workspaces/codespaces-blank/resources/SF_2022-02-27_GER_LUTH1912_(LUTHER_1912).xml`
- **Concordance**: `/workspaces/codespaces-blank/resources/SF_2022-02-27_GER_LUTH1912-KOK_(DIE_LUTHERBIBEL_VON_1912_-_KONKORDANZ).xml`

---

## 12. Document History

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2026-01-24 | Research Agent | Initial domain analysis |
