# Claude Flow V3 Integration for LiederKonkordanz

**Project:** German Hymn Concordance Tool
**Version:** 1.0
**Date:** 2026-01-24
**Status:** Integration Specification

---

## Table of Contents

1. [Overview](#1-overview)
2. [Self-Learning System Integration](#2-self-learning-system-integration)
3. [Security Features Integration](#3-security-features-integration)
4. [Hooks Integration](#4-hooks-integration)
5. [Performance Optimizations](#5-performance-optimizations)
6. [Memory Patterns](#6-memory-patterns)
7. [CLI Command Reference](#7-cli-command-reference)
8. [Implementation Roadmap](#8-implementation-roadmap)

---

## 1. Overview

This document specifies how Claude Flow V3 capabilities integrate with the LiederKonkordanz hymn concordance application. The integration focuses on five key areas:

| Area | Primary Benefit | Key Components |
|------|-----------------|----------------|
| Self-Learning | Improved search relevance over time | RuVector, SONA, trajectory tracking |
| Security | Safe XML parsing, XSS prevention | Input validation, path security |
| Hooks | Automated learning and optimization | pre/post task, session management |
| Performance | Fast search (<100ms target) | HNSW indexing, caching, workers |
| Memory | Persistent pattern storage | Cross-session learning, feedback |

### Architecture Alignment

LiederKonkordanz uses Clean Architecture with Offline-First adaptations. Claude Flow V3 integrates at multiple layers:

```
+----------------------------------------------------------+
|                    Presentation Layer                      |
|  [Claude Flow: session hooks, user feedback capture]      |
+----------------------------------------------------------+
|                   Application Layer                        |
|  [Claude Flow: pre/post-task hooks, routing, workers]     |
+----------------------------------------------------------+
|                     Domain Layer                           |
|  [Claude Flow: pattern memory, relevance learning]        |
+----------------------------------------------------------+
|                  Infrastructure Layer                      |
|  [Claude Flow: HNSW indexing, security, embeddings]       |
+----------------------------------------------------------+
```

---

## 2. Self-Learning System Integration

### 2.1 RuVector Intelligence System

The RuVector system enables the LiederKonkordanz to learn from user interactions and improve search relevance over time.

#### Components

| Component | Function | LiederKonkordanz Application |
|-----------|----------|------------------------------|
| **SONA** | Self-Optimizing Neural Architecture | Adapt search weights based on user clicks |
| **MoE** | Mixture of Experts routing | Route queries to optimal search strategy |
| **HNSW** | 150x-12,500x faster vector search | Speed up hymn/verse semantic matching |
| **EWC++** | Prevent catastrophic forgetting | Preserve learned patterns across sessions |

#### 4-Step Intelligence Pipeline for Search

```
1. RETRIEVE: User searches "Auferstehung" (resurrection)
   -> HNSW finds similar past queries and successful results

2. JUDGE: Track which results user clicks/selects
   -> Generate verdicts: clicked=success, ignored=failure

3. DISTILL: Extract patterns from successful searches
   -> "Users searching Easter themes prefer egb-99, egb-100"

4. CONSOLIDATE: Store without overwriting prior learning
   -> EWC++ preserves Christmas hymn patterns when learning Easter
```

#### CLI Commands for Intelligence

```bash
# Initialize intelligence system for the project
npx @claude-flow/cli@latest hooks intelligence --init --project liederkonkordanz

# Start a search trajectory (tracks user search session)
npx @claude-flow/cli@latest hooks intelligence trajectory-start \
  --session-id "user-session-123" \
  --context "hymn-search"

# Record a search step
npx @claude-flow/cli@latest hooks intelligence trajectory-step \
  --session-id "user-session-123" \
  --action "search" \
  --query "Auferstehung" \
  --results-count 15

# Record user selection (implicit feedback)
npx @claude-flow/cli@latest hooks intelligence trajectory-step \
  --session-id "user-session-123" \
  --action "select" \
  --item-id "egb-99" \
  --rank-position 3

# End trajectory with verdict
npx @claude-flow/cli@latest hooks intelligence trajectory-end \
  --session-id "user-session-123" \
  --verdict "success" \
  --final-selection "egb-99"

# Search for learned patterns
npx @claude-flow/cli@latest hooks intelligence pattern-search \
  --query "resurrection Easter hymns" \
  --limit 10

# View learning statistics
npx @claude-flow/cli@latest hooks intelligence stats
```

### 2.2 Neural Pattern Training

Train neural patterns on successful search-to-selection mappings.

```bash
# Train on successful search patterns
npx @claude-flow/cli@latest neural train \
  --pattern-type "search-relevance" \
  --data-source "search-history" \
  --epochs 10 \
  --namespace liederkonkordanz

# Predict optimal results for new query
npx @claude-flow/cli@latest neural predict \
  --input "Gottes Liebe Suender" \
  --model "search-relevance" \
  --top-k 5

# List learned patterns
npx @claude-flow/cli@latest neural patterns --list --namespace liederkonkordanz

# Optimize model based on recent feedback
npx @claude-flow/cli@latest neural optimize \
  --model "search-relevance" \
  --recent-feedback 100
```

### 2.3 Memory Store/Retrieve for Patterns

Store and retrieve learned patterns for cross-session persistence.

```bash
# Store successful search pattern
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz \
  --key "pattern/query/resurrection" \
  --value '{
    "queryNormalized": "auferstehung",
    "topHymns": ["egb-99", "egb-100", "gl-318"],
    "avgClickPosition": 2.3,
    "selectionRate": 0.78,
    "lastUpdated": "2026-01-24"
  }'

# Store user preference pattern
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz \
  --key "pattern/user-pref/hymnbook" \
  --value '{
    "preferredHymnbook": "egb",
    "secondaryHymnbook": "gl",
    "showVerseNumbers": true
  }'

# Retrieve pattern for search optimization
npx @claude-flow/cli@latest memory retrieve \
  --namespace liederkonkordanz \
  --key "pattern/query/resurrection"

# Semantic search for related patterns
npx @claude-flow/cli@latest memory search \
  --namespace liederkonkordanz \
  --query "Easter celebration hymns" \
  --limit 5
```

### 2.4 Trajectory Tracking for Search Sessions

Track complete user search journeys to understand behavior.

```typescript
// Integration point in SearchService
interface TrajectoryStep {
  timestamp: number;
  action: 'query' | 'filter' | 'select' | 'export' | 'refine';
  data: {
    query?: string;
    filters?: Record<string, any>;
    selectedId?: string;
    exportFormat?: string;
    refinedQuery?: string;
  };
}

// Example trajectory for a user session
const trajectoryExample = [
  { action: 'query', data: { query: 'Johannes 3,16' } },
  { action: 'filter', data: { filters: { hymnbook: 'egb' } } },
  { action: 'select', data: { selectedId: 'egb-341' } },
  { action: 'refine', data: { refinedQuery: 'Johannes 3,16 Liebe' } },
  { action: 'select', data: { selectedId: 'egb-209' } },
  { action: 'export', data: { exportFormat: 'csv' } }
];
```

---

## 3. Security Features Integration

### 3.1 Input Validation with Zod

Validate all user inputs before processing.

```typescript
import { z } from 'zod';

// Search query validation schema
const SearchQuerySchema = z.object({
  query: z.string()
    .min(1, 'Query required')
    .max(500, 'Query too long')
    .refine(val => !/<script/i.test(val), 'Invalid characters'),

  hymnbooks: z.array(z.enum(['egb', 'gl', 'wolgagesangbuch', 'liederschatz']))
    .optional(),

  minRelevance: z.number()
    .min(0)
    .max(1)
    .optional()
    .default(0.3),

  limit: z.number()
    .int()
    .min(1)
    .max(100)
    .optional()
    .default(50)
});

// Bible reference validation
const BibleReferenceSchema = z.object({
  book: z.string().regex(/^[A-Za-z\u00C0-\u017F0-9.\s]+$/),
  chapter: z.number().int().min(1).max(150),
  verse: z.number().int().min(1).max(200).optional(),
  verseEnd: z.number().int().min(1).max(200).optional()
});

// Export options validation
const ExportOptionsSchema = z.object({
  format: z.enum(['csv', 'xlsx', 'html', 'pdf']),
  listType: z.enum(['bible-to-hymns', 'keywords-to-hymns', 'full-concordance']),
  delimiter: z.enum([',', ';', '\t']).optional(),
  includeHeader: z.boolean().optional(),
  locale: z.enum(['de-DE', 'en-US']).optional().default('de-DE')
});
```

```bash
# CLI validation check (development/testing)
npx @claude-flow/cli@latest security validate \
  --schema "search-query" \
  --input '{"query": "Auferstehung", "limit": 50}'
```

### 3.2 Path Traversal Prevention

Protect XML import from path traversal attacks.

```typescript
import { PathValidator } from '@claude-flow/security';

class SecureXMLImporter {
  private pathValidator = new PathValidator({
    allowedRoots: ['/data/hymnbooks', '/data/bible', '/data/concordance'],
    blockPatterns: ['..', '~', '%2e%2e'],
    maxPathLength: 256
  });

  async importXML(filePath: string): Promise<XMLDocument> {
    // Validate path before any file operation
    const validationResult = this.pathValidator.validate(filePath);

    if (!validationResult.valid) {
      throw new SecurityError(
        `Path validation failed: ${validationResult.reason}`,
        'PATH_TRAVERSAL_BLOCKED'
      );
    }

    // Proceed with safe path
    return this.parseXML(validationResult.sanitizedPath);
  }
}
```

```bash
# Security scan for path vulnerabilities
npx @claude-flow/cli@latest security scan \
  --type path-traversal \
  --target ./src/infrastructure/parsers
```

### 3.3 Safe XML Parsing

Prevent XML injection and XXE attacks.

```typescript
import { SafeExecutor } from '@claude-flow/security';

class SecureXMLParser {
  private executor = new SafeExecutor({
    timeout: 30000,           // 30 second timeout
    maxMemory: 256 * 1024,    // 256MB limit
    disableExternalEntities: true,
    disableDTD: true
  });

  async parse(xmlContent: string): Promise<ParsedDocument> {
    // Sanitize XML before parsing
    const sanitized = this.sanitizeXML(xmlContent);

    // Parse in sandboxed context
    return this.executor.execute(async () => {
      const parser = new DOMParser();
      const doc = parser.parseFromString(sanitized, 'text/xml');

      // Check for parse errors
      const parseError = doc.querySelector('parsererror');
      if (parseError) {
        throw new XMLParseError(parseError.textContent || 'Parse failed');
      }

      return this.transformToModel(doc);
    });
  }

  private sanitizeXML(xml: string): string {
    // Remove DOCTYPE declarations (prevent XXE)
    let sanitized = xml.replace(/<!DOCTYPE[^>]*>/gi, '');

    // Remove processing instructions except xml declaration
    sanitized = sanitized.replace(/<\?(?!xml)[^?]*\?>/gi, '');

    // Remove CDATA if suspicious
    if (/<!\[CDATA\[.*<script/i.test(sanitized)) {
      throw new SecurityError('Suspicious CDATA content', 'XML_INJECTION');
    }

    return sanitized;
  }
}
```

```bash
# Audit XML parsing security
npx @claude-flow/cli@latest security audit \
  --component xml-parser \
  --depth full \
  --report ./security-reports/xml-audit.json
```

### 3.4 XSS Prevention for Exports

Sanitize all content before HTML export.

```typescript
import DOMPurify from 'dompurify';

class SecureHTMLExporter {
  private purifyConfig = {
    ALLOWED_TAGS: ['table', 'thead', 'tbody', 'tr', 'th', 'td',
                   'h1', 'h2', 'p', 'span', 'strong', 'em'],
    ALLOWED_ATTR: ['class', 'id', 'colspan', 'rowspan'],
    FORBID_TAGS: ['script', 'style', 'iframe', 'object', 'embed'],
    FORBID_ATTR: ['onclick', 'onerror', 'onload', 'style']
  };

  sanitizeContent(content: string): string {
    return DOMPurify.sanitize(content, this.purifyConfig);
  }

  generateSafeHTML(rows: ExportRow[]): string {
    const sanitizedRows = rows.map(row => ({
      ...row,
      hymnTitle: this.sanitizeContent(row.hymnTitle),
      verseText: this.sanitizeContent(row.verseText || ''),
      lineText: this.sanitizeContent(row.lineText || '')
    }));

    return this.buildHTML(sanitizedRows);
  }
}
```

```bash
# Scan exports for XSS vulnerabilities
npx @claude-flow/cli@latest security scan \
  --type xss \
  --target ./src/infrastructure/adapters/export

# Generate security report
npx @claude-flow/cli@latest security report \
  --format html \
  --output ./security-reports/export-security.html
```

---

## 4. Hooks Integration

### 4.1 Search Operation Hooks (pre-task / post-task)

#### pre-task: Before Search Execution

```bash
# Get search optimization recommendations before query
npx @claude-flow/cli@latest hooks pre-task \
  --description "semantic hymn search" \
  --context '{
    "queryType": "bible-reference",
    "query": "Johannes 3,16",
    "hymnbooks": ["egb", "gl"]
  }' \
  --coordinate-swarm false

# Response includes:
# - Optimal search strategy recommendation
# - Cached similar query results
# - Expected latency estimate
# - Suggested result count
```

#### post-task: After Search Completion

```bash
# Record search outcome for learning
npx @claude-flow/cli@latest hooks post-task \
  --task-id "search-$(date +%s)" \
  --success true \
  --store-results true \
  --metrics '{
    "queryLatencyMs": 87,
    "resultCount": 23,
    "topScore": 0.94,
    "searchType": "hybrid"
  }'
```

#### Integration Code

```typescript
class SearchServiceWithHooks {
  async search(query: SearchQuery): Promise<SearchResult[]> {
    const taskId = `search-${Date.now()}`;

    // Pre-task: Get optimization hints
    const preTaskResult = await this.executeHook('pre-task', {
      description: 'semantic hymn search',
      context: JSON.stringify({
        queryType: query.type,
        query: query.text,
        hymnbooks: query.hymnbooks
      })
    });

    // Apply recommendations from pre-task
    const optimizedQuery = this.applyRecommendations(query, preTaskResult);

    const startTime = performance.now();
    let results: SearchResult[];
    let success = true;

    try {
      results = await this.executeSearch(optimizedQuery);
    } catch (error) {
      success = false;
      throw error;
    } finally {
      const latency = performance.now() - startTime;

      // Post-task: Record for learning
      await this.executeHook('post-task', {
        taskId,
        success,
        storeResults: true,
        metrics: JSON.stringify({
          queryLatencyMs: latency,
          resultCount: results?.length || 0,
          topScore: results?.[0]?.score || 0,
          searchType: optimizedQuery.strategy
        })
      });
    }

    return results;
  }
}
```

### 4.2 Import Operation Hooks (pre-edit / post-edit)

#### pre-edit: Before XML Import

```bash
# Get context before importing hymnal data
npx @claude-flow/cli@latest hooks pre-edit \
  --file "Wolgagesangbuch.xml" \
  --operation "import" \
  --context '{
    "hymnbookId": "wolgagesangbuch",
    "expectedSongs": 400,
    "format": "THEME-SONG-VERS"
  }'

# Response includes:
# - Previous import status
# - Schema validation recommendations
# - Embedding model readiness
# - Storage quota check
```

#### post-edit: After XML Import

```bash
# Record import outcome and train patterns
npx @claude-flow/cli@latest hooks post-edit \
  --file "Wolgagesangbuch.xml" \
  --success true \
  --train-neural true \
  --metrics '{
    "songsImported": 412,
    "versesTotal": 2048,
    "embeddingsGenerated": 2048,
    "importDurationMs": 45000
  }'
```

#### Integration Code

```typescript
class XMLImporterWithHooks {
  async importHymnbook(file: File): Promise<ImportResult> {
    // Pre-edit: Get context and validation
    const preEditResult = await this.executeHook('pre-edit', {
      file: file.name,
      operation: 'import'
    });

    // Check recommendations
    if (preEditResult.warnings?.includes('LOW_STORAGE')) {
      await this.handleLowStorage();
    }

    const startTime = performance.now();
    let result: ImportResult;
    let success = true;

    try {
      // Parse XML
      const content = await file.text();
      const hymns = await this.parser.parse(content);

      // Generate embeddings
      const embeddings = await this.embeddingService.generateBatch(
        hymns.map(h => h.text)
      );

      // Store in IndexedDB
      await this.storage.bulkPutHymns(hymns);
      await this.storage.bulkPutEmbeddings(embeddings);

      result = {
        songsImported: hymns.length,
        versesTotal: hymns.reduce((sum, h) => sum + h.stanzas.length, 0),
        embeddingsGenerated: embeddings.size
      };
    } catch (error) {
      success = false;
      throw error;
    } finally {
      const duration = performance.now() - startTime;

      // Post-edit: Record and train
      await this.executeHook('post-edit', {
        file: file.name,
        success,
        trainNeural: true,
        metrics: JSON.stringify({
          ...result,
          importDurationMs: duration
        })
      });
    }

    return result;
  }
}
```

### 4.3 Session Management Hooks

#### session-start: Initialize User Session

```bash
# Start session with auto-configuration
npx @claude-flow/cli@latest hooks session-start \
  --session-id "user-$(date +%s)" \
  --auto-configure true \
  --restore-context true

# Restores:
# - User preferences
# - Recent search history
# - Learned patterns for this user
# - Last export settings
```

#### session-end: Persist Session State

```bash
# End session with full persistence
npx @claude-flow/cli@latest hooks session-end \
  --session-id "user-12345" \
  --generate-summary true \
  --export-metrics true \
  --persist-state true

# Persists:
# - Search patterns from this session
# - Click-through data
# - Export preferences
# - Performance metrics
```

#### session-restore: Resume Previous Session

```bash
# Restore latest session
npx @claude-flow/cli@latest hooks session-restore --latest

# Restore specific session
npx @claude-flow/cli@latest hooks session-restore \
  --session-id "user-12345"
```

### 4.4 Background Worker Dispatch

#### optimize: Performance Optimization

```bash
# Trigger optimization after major operations
npx @claude-flow/cli@latest hooks worker dispatch \
  --trigger optimize \
  --context '{
    "target": "search-index",
    "lastOptimized": "2026-01-20",
    "currentSize": "45MB"
  }'
```

#### audit: Security Analysis

```bash
# Trigger security audit after import
npx @claude-flow/cli@latest hooks worker dispatch \
  --trigger audit \
  --context '{
    "scope": "imported-data",
    "files": ["Wolgagesangbuch.xml"],
    "checks": ["xss", "injection", "malformed"]
  }'
```

#### map: Codebase/Data Mapping

```bash
# Update data mapping after changes
npx @claude-flow/cli@latest hooks worker dispatch \
  --trigger map \
  --context '{
    "scope": "hymnal-data",
    "changes": ["new-hymnbook-imported"],
    "updateIndex": true
  }'
```

#### Worker Status Check

```bash
# List all workers and their status
npx @claude-flow/cli@latest hooks worker list

# Check specific worker status
npx @claude-flow/cli@latest hooks worker status --worker optimize

# Detect which workers should run
npx @claude-flow/cli@latest hooks worker detect \
  --context '{
    "recentActions": ["import", "search", "export"],
    "timeSinceOptimize": "7d"
  }'
```

---

## 5. Performance Optimizations

### 5.1 HNSW Indexing Integration

The LiederKonkordanz uses HNSW for fast semantic search. Claude Flow V3 enhances this with optimized implementations.

```typescript
// HNSW configuration for hymn/verse corpus
interface HNSWIntegration {
  config: {
    space: 'cosine';           // Semantic similarity
    dim: 384;                  // Multilingual model dimension
    maxElements: 100000;       // Room for growth
    M: 16;                     // Connections per layer
    efConstruction: 200;       // Build quality
    efSearch: 50;              // Runtime quality (adjustable)
  };

  // Performance targets
  targets: {
    indexBuild: '<30s for full corpus';
    queryTime: '<10ms for top-50';
    memoryUsage: '<100MB for index';
  };
}
```

```bash
# Initialize HNSW-optimized memory
npx @claude-flow/cli@latest memory init \
  --backend hnsw \
  --dimension 384 \
  --metric cosine \
  --max-elements 100000

# Check HNSW index status
npx @claude-flow/cli@latest memory stats --detailed

# Optimize index periodically
npx @claude-flow/cli@latest hooks worker dispatch --trigger optimize
```

### 5.2 Embeddings with Quantization

Reduce memory usage while maintaining search quality.

```bash
# Initialize embeddings with quantization
npx @claude-flow/cli@latest embeddings init \
  --model "multilingual-e5-small" \
  --dimension 384 \
  --quantization int8 \
  --cache-path "./data/embeddings-cache"

# Generate embeddings for new content
npx @claude-flow/cli@latest embeddings batch \
  --input "./data/hymns.json" \
  --output "./data/embeddings/" \
  --batch-size 32 \
  --progress true

# Search with quantized embeddings
npx @claude-flow/cli@latest embeddings search \
  --query "Gottes Liebe" \
  --limit 50 \
  --threshold 0.3
```

#### Quantization Benefits

| Mode | Memory Reduction | Speed Impact | Quality Loss |
|------|------------------|--------------|--------------|
| float32 (baseline) | 0% | baseline | 0% |
| float16 | 50% | +10% | <1% |
| int8 | 75% | +20% | <2% |
| int4 | 87.5% | +30% | 3-5% |

### 5.3 Background Workers for Heavy Operations

Offload compute-intensive tasks to background workers.

```typescript
// Worker configuration for LiederKonkordanz
const workerConfig = {
  // Embedding generation worker
  embedding: {
    priority: 'normal',
    maxConcurrent: 2,
    batchSize: 32,
    timeout: 60000
  },

  // Index building worker
  indexing: {
    priority: 'low',
    maxConcurrent: 1,
    progressReporting: true
  },

  // Export generation worker
  export: {
    priority: 'normal',
    maxConcurrent: 1,
    streaming: true
  }
};
```

```bash
# Start background daemon
npx @claude-flow/cli@latest daemon start

# Monitor worker activity
npx @claude-flow/cli@latest daemon status

# Dispatch specific worker task
npx @claude-flow/cli@latest hooks worker dispatch \
  --trigger benchmark \
  --context '{"target": "search-latency"}'
```

### 5.4 Caching Strategies

Multi-tier caching for optimal performance.

```typescript
// Caching integration points
interface CacheStrategy {
  // L1: In-memory LRU cache
  memory: {
    maxSize: '50MB',
    ttl: '10min',
    targets: ['recent-queries', 'hot-embeddings']
  };

  // L2: IndexedDB cache
  indexedDB: {
    maxSize: '200MB',
    ttl: '7d',
    targets: ['all-embeddings', 'parsed-hymns', 'search-results']
  };

  // L3: Cache API (Service Worker)
  cacheAPI: {
    maxSize: '100MB',
    ttl: '30d',
    targets: ['xml-sources', 'model-files', 'static-assets']
  };
}
```

```bash
# Check cache status
npx @claude-flow/cli@latest memory stats

# Warm cache with common queries
npx @claude-flow/cli@latest memory store \
  --namespace cache \
  --key "warm/common-queries" \
  --value '["Auferstehung", "Weihnachten", "Taufe", "Johannes 3,16"]'

# Clear old cache entries
npx @claude-flow/cli@latest memory list \
  --namespace cache \
  --older-than 7d \
  --format json | xargs -I {} npx @claude-flow/cli@latest memory delete --key {}
```

---

## 6. Memory Patterns

### 6.1 Store Successful Search Patterns

Track which search strategies yield good results.

```bash
# Store pattern after successful search session
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz/patterns \
  --key "search/bible-ref/high-relevance" \
  --value '{
    "pattern": "bible-reference-to-hymn",
    "characteristics": {
      "queryHasBibleRef": true,
      "hymnbookFilter": "any",
      "minRelevance": 0.7
    },
    "optimalStrategy": {
      "primarySearch": "reference-lookup",
      "secondarySearch": "semantic",
      "fusionWeight": {"reference": 0.6, "semantic": 0.3, "lexical": 0.1}
    },
    "metrics": {
      "avgClickPosition": 1.8,
      "selectionRate": 0.82,
      "avgSessionDuration": "45s"
    }
  }'
```

### 6.2 Learn from User Feedback (Click-Through)

Implicit feedback from user behavior.

```typescript
// Click-through data structure
interface ClickThroughData {
  queryId: string;
  query: string;
  timestamp: number;
  results: Array<{
    id: string;
    rank: number;
    score: number;
    clicked: boolean;
    dwellTime?: number;    // Time spent on result
    exported?: boolean;    // Added to export list
  }>;
}

// Relevance adjustment formula
function calculateRelevanceAdjustment(data: ClickThroughData): number {
  const clickedRanks = data.results
    .filter(r => r.clicked)
    .map(r => r.rank);

  // Good: clicking high-ranked results
  // Bad: clicking low-ranked results (ranking was wrong)
  const avgClickRank = clickedRanks.reduce((a, b) => a + b, 0) / clickedRanks.length;

  // Adjustment factor: positive if clicks match ranking, negative otherwise
  return (5 - avgClickRank) / 5;  // Range: -0.8 to 1.0
}
```

```bash
# Store click-through feedback
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz/feedback \
  --key "clickthrough/$(date +%Y%m%d)" \
  --value '{
    "sessions": 47,
    "totalQueries": 156,
    "avgClickPosition": 2.3,
    "selectionRate": 0.74,
    "exportRate": 0.23
  }'

# Aggregate feedback for learning
npx @claude-flow/cli@latest memory search \
  --namespace liederkonkordanz/feedback \
  --query "clickthrough" \
  --limit 30
```

### 6.3 Cross-Session Persistence

Maintain learning across user sessions and app updates.

```bash
# Session persistence structure
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz/sessions \
  --key "user-preferences/default" \
  --value '{
    "version": "1.0",
    "preferences": {
      "defaultHymnbook": "egb",
      "resultsPerPage": 25,
      "showRelevanceScores": true,
      "exportFormat": "csv"
    },
    "learned": {
      "preferredSearchType": "hybrid",
      "relevanceThreshold": 0.35,
      "topHymnbooks": ["egb", "gl", "wolgagesangbuch"]
    },
    "history": {
      "recentQueries": ["Auferstehung", "Johannes 3,16", "Taufe"],
      "recentExports": ["bible-to-hymns", "keywords-to-hymns"],
      "lastSession": "2026-01-24T10:30:00Z"
    }
  }'

# Restore on session start
npx @claude-flow/cli@latest memory retrieve \
  --namespace liederkonkordanz/sessions \
  --key "user-preferences/default"
```

### 6.4 Pattern Evolution Over Time

Track how patterns evolve with usage.

```bash
# Store pattern version history
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz/evolution \
  --key "pattern-history/search-weights/v3" \
  --value '{
    "version": 3,
    "timestamp": "2026-01-24",
    "previousVersion": 2,
    "changes": {
      "semanticWeight": {"from": 0.4, "to": 0.45},
      "lexicalWeight": {"from": 0.4, "to": 0.35},
      "referenceWeight": {"from": 0.2, "to": 0.2}
    },
    "reason": "User feedback showed preference for semantic matches",
    "metrics": {
      "selectionRateBefore": 0.71,
      "selectionRateAfter": 0.78
    }
  }'
```

---

## 7. CLI Command Reference

### 7.1 Essential Commands for LiederKonkordanz

```bash
# ===== INITIALIZATION =====

# Initialize Claude Flow for the project
npx @claude-flow/cli@latest init \
  --project liederkonkordanz \
  --preset offline-first \
  --memory-backend hybrid

# Run diagnostics
npx @claude-flow/cli@latest doctor --fix

# Start daemon for background processing
npx @claude-flow/cli@latest daemon start


# ===== MEMORY OPERATIONS =====

# Store pattern
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz \
  --key "pattern-name" \
  --value "pattern-data"

# Search patterns (semantic)
npx @claude-flow/cli@latest memory search \
  --namespace liederkonkordanz \
  --query "search terms" \
  --limit 10

# List all patterns
npx @claude-flow/cli@latest memory list \
  --namespace liederkonkordanz

# Retrieve specific pattern
npx @claude-flow/cli@latest memory retrieve \
  --namespace liederkonkordanz \
  --key "pattern-name"

# Memory statistics
npx @claude-flow/cli@latest memory stats


# ===== HOOKS =====

# Pre-task hook (before operations)
npx @claude-flow/cli@latest hooks pre-task \
  --description "task description"

# Post-task hook (after operations)
npx @claude-flow/cli@latest hooks post-task \
  --task-id "task-id" \
  --success true \
  --store-results true

# Pre-edit hook (before data changes)
npx @claude-flow/cli@latest hooks pre-edit \
  --file "filename" \
  --operation "import"

# Post-edit hook (after data changes)
npx @claude-flow/cli@latest hooks post-edit \
  --file "filename" \
  --success true \
  --train-neural true

# Session hooks
npx @claude-flow/cli@latest hooks session-start --session-id "id"
npx @claude-flow/cli@latest hooks session-end --generate-summary true
npx @claude-flow/cli@latest hooks session-restore --latest


# ===== INTELLIGENCE =====

# Trajectory tracking
npx @claude-flow/cli@latest hooks intelligence trajectory-start --session-id "id"
npx @claude-flow/cli@latest hooks intelligence trajectory-step --action "search"
npx @claude-flow/cli@latest hooks intelligence trajectory-end --verdict "success"

# Pattern operations
npx @claude-flow/cli@latest hooks intelligence pattern-store \
  --key "pattern-key" \
  --value "pattern-data"
npx @claude-flow/cli@latest hooks intelligence pattern-search \
  --query "search query"

# Intelligence statistics
npx @claude-flow/cli@latest hooks intelligence stats


# ===== NEURAL TRAINING =====

# Train on patterns
npx @claude-flow/cli@latest neural train \
  --pattern-type "search-relevance" \
  --epochs 10

# Predict optimal results
npx @claude-flow/cli@latest neural predict \
  --input "query text"

# List patterns
npx @claude-flow/cli@latest neural patterns --list


# ===== BACKGROUND WORKERS =====

# List workers
npx @claude-flow/cli@latest hooks worker list

# Dispatch worker
npx @claude-flow/cli@latest hooks worker dispatch \
  --trigger optimize

# Check worker status
npx @claude-flow/cli@latest hooks worker status


# ===== SECURITY =====

# Security scan
npx @claude-flow/cli@latest security scan \
  --type xss,injection,path-traversal \
  --target ./src

# Security audit
npx @claude-flow/cli@latest security audit \
  --depth full

# Generate security report
npx @claude-flow/cli@latest security report \
  --format html \
  --output ./security-report.html


# ===== PERFORMANCE =====

# Run benchmark
npx @claude-flow/cli@latest performance benchmark \
  --target search-latency

# Profile operation
npx @claude-flow/cli@latest performance profile \
  --target "search" \
  --duration 60

# View metrics
npx @claude-flow/cli@latest performance metrics


# ===== EMBEDDINGS =====

# Initialize embeddings
npx @claude-flow/cli@latest embeddings init \
  --model "multilingual-e5-small" \
  --quantization int8

# Generate embeddings
npx @claude-flow/cli@latest embeddings batch \
  --input "./data/hymns.json" \
  --output "./data/embeddings/"

# Search embeddings
npx @claude-flow/cli@latest embeddings search \
  --query "search text" \
  --limit 50
```

### 7.2 Development Workflow Commands

```bash
# ===== BEFORE STARTING WORK =====

# Check memory for existing patterns
npx @claude-flow/cli@latest memory search \
  --query "search optimization" \
  --namespace liederkonkordanz

# Get routing recommendation
npx @claude-flow/cli@latest hooks route \
  --task "implement semantic search improvements"

# Restore previous session context
npx @claude-flow/cli@latest hooks session-restore --latest


# ===== AFTER COMPLETING WORK =====

# Store successful pattern
npx @claude-flow/cli@latest memory store \
  --namespace liederkonkordanz/patterns \
  --key "optimization/search-fusion" \
  --value "implemented RRF with dynamic weights"

# Train neural patterns
npx @claude-flow/cli@latest hooks post-edit \
  --file "SearchService.ts" \
  --train-neural true

# Record task completion
npx @claude-flow/cli@latest hooks post-task \
  --task-id "search-optimization" \
  --success true \
  --store-results true

# Dispatch workers
npx @claude-flow/cli@latest hooks worker dispatch --trigger optimize
npx @claude-flow/cli@latest hooks worker dispatch --trigger testgaps


# ===== PERIODIC MAINTENANCE =====

# Run security audit
npx @claude-flow/cli@latest security scan --depth full

# Performance benchmark
npx @claude-flow/cli@latest performance benchmark --suite all

# Update codebase map
npx @claude-flow/cli@latest hooks worker dispatch --trigger map

# Export metrics
npx @claude-flow/cli@latest hooks session-end --export-metrics true
```

---

## 8. Implementation Roadmap

### Phase 1: Foundation (Week 1-2)

| Task | CLI Commands | Priority |
|------|--------------|----------|
| Initialize Claude Flow | `init`, `doctor`, `daemon start` | High |
| Set up memory namespaces | `memory store --namespace liederkonkordanz/*` | High |
| Configure HNSW indexing | `memory init --backend hnsw` | High |
| Implement Zod validation | Security package integration | High |

### Phase 2: Core Hooks (Week 3-4)

| Task | CLI Commands | Priority |
|------|--------------|----------|
| Search pre/post hooks | `hooks pre-task`, `hooks post-task` | High |
| Import pre/post hooks | `hooks pre-edit`, `hooks post-edit` | High |
| Session management | `hooks session-start/end/restore` | Medium |
| Click-through tracking | `intelligence trajectory-*` | Medium |

### Phase 3: Security (Week 5-6)

| Task | CLI Commands | Priority |
|------|--------------|----------|
| XML parser security | `security scan --type injection` | High |
| Path validation | `security scan --type path-traversal` | High |
| XSS prevention | `security scan --type xss` | High |
| Security audit pipeline | `security audit --depth full` | Medium |

### Phase 4: Learning System (Week 7-8)

| Task | CLI Commands | Priority |
|------|--------------|----------|
| Pattern storage | `memory store --namespace patterns` | High |
| Neural training setup | `neural train`, `neural predict` | Medium |
| Feedback aggregation | `intelligence pattern-store` | Medium |
| Cross-session learning | `session-restore`, pattern evolution | Medium |

### Phase 5: Performance (Week 9-10)

| Task | CLI Commands | Priority |
|------|--------------|----------|
| Quantized embeddings | `embeddings init --quantization int8` | High |
| Background workers | `daemon start`, `worker dispatch` | Medium |
| Caching optimization | `memory stats`, cache warming | Medium |
| Performance benchmarks | `performance benchmark` | Medium |

---

## Appendix A: Integration Checklist

### Infrastructure Layer Integration

- [ ] HNSW vector index initialized with Claude Flow memory backend
- [ ] XML parsers use SafeExecutor for sandboxed parsing
- [ ] PathValidator integrated for all file operations
- [ ] Embeddings use quantization for memory efficiency
- [ ] Export generators sanitize with DOMPurify

### Application Layer Integration

- [ ] SearchService wraps operations with pre/post-task hooks
- [ ] ImportService wraps operations with pre/post-edit hooks
- [ ] ExportService logs operations for learning
- [ ] All services use Zod validation for inputs

### Domain Layer Integration

- [ ] RelevanceCalculator uses learned patterns from memory
- [ ] ScoreNormalizer adapts based on user feedback
- [ ] SearchResult ranking incorporates neural predictions

### Presentation Layer Integration

- [ ] Session hooks initialized on app load
- [ ] User actions trigger trajectory tracking
- [ ] Session state persisted on close/refresh

---

## Appendix B: Namespace Structure

```
liederkonkordanz/
  patterns/
    search/
      bible-ref/
      keyword/
      semantic/
    import/
    export/
  feedback/
    clickthrough/
    explicit/
  sessions/
    user-preferences/
    active/
    history/
  evolution/
    pattern-history/
    metrics/
  cache/
    queries/
    embeddings/
```

---

## Appendix C: Environment Variables

```bash
# Claude Flow Configuration
CLAUDE_FLOW_CONFIG=./claude-flow.config.json
CLAUDE_FLOW_LOG_LEVEL=info
CLAUDE_FLOW_MEMORY_BACKEND=hybrid
CLAUDE_FLOW_MEMORY_PATH=./data/memory

# LiederKonkordanz Specific
LIEDERKONKORDANZ_HNSW_M=16
LIEDERKONKORDANZ_HNSW_EF_CONSTRUCTION=200
LIEDERKONKORDANZ_EMBEDDING_MODEL=multilingual-e5-small
LIEDERKONKORDANZ_EMBEDDING_QUANTIZATION=int8
LIEDERKONKORDANZ_MIN_RELEVANCE=0.3
```

---

**Document Version:** 1.0
**Last Updated:** 2026-01-24
**Maintainer:** LiederKonkordanz Development Team

---

*This integration specification enables the LiederKonkordanz hymn concordance application to leverage Claude Flow V3's self-learning, security, and performance capabilities for an intelligent, adaptive search experience.*
