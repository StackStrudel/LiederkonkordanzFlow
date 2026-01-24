# ADR-005: Export System Architecture

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application must generate exportable concordance lists in multiple formats:

### Export Types

**List A: Bible Reference to Hymns**
- Input: Bible book, chapter, verse range
- Output: All hymns referencing those verses
- Format: Table with verse reference, hymn number, hymn title, relevance

**List B: Keywords to Hymns**
- Input: Theological keyword or theme
- Output: All hymns containing/relating to that keyword
- Format: Table with keyword, hymn number, hymn title, occurrence type

### Output Formats Required

| Format | Use Case | Requirements |
|--------|----------|--------------|
| CSV | Import to Excel/Sheets | UTF-8, proper escaping, German locale |
| Excel (XLSX) | Direct use in Office | Formatting, multiple sheets, filters |
| HTML (Standalone) | Share without app | Embedded CSS, optional search, printable |
| PDF | Print/Archive | Formatted, paginated, professional layout |

### Constraints

- All generation must happen client-side (offline capable)
- Large exports (full concordance) may have 50,000+ rows
- Must handle German characters (umlauts, eszett)
- Export files should be reasonably sized

## Decision

**We will implement a Streaming Export Architecture with pluggable formatters, using Web Workers for heavy processing and client-side libraries for format generation.**

### Architecture Overview

```
+-------------------------------------------------------------------+
|                       Export Request                               |
|  (List type, scope, format, options)                              |
+-------------------------------------------------------------------+
                              |
                              v
+-------------------------------------------------------------------+
|                     Export Orchestrator                            |
|  - Validates request                                              |
|  - Selects data sources                                           |
|  - Coordinates streaming                                          |
+-------------------------------------------------------------------+
                              |
          +-------------------+-------------------+
          |                                       |
          v                                       v
+-------------------+                   +-------------------+
|  Data Stream      |                   |  Format Generator |
|  Generator        |                   |  (Web Worker)     |
|  (Chunked query)  |                   |                   |
+-------------------+                   +-------------------+
          |                                       |
          +-------------------+-------------------+
                              |
                              v
+-------------------------------------------------------------------+
|                     File Builder                                   |
|  - Accumulates chunks                                             |
|  - Manages memory                                                 |
|  - Creates download                                               |
+-------------------------------------------------------------------+
                              |
                              v
                        Blob Download
```

### Component Specifications

#### 1. Export Configuration

```typescript
interface ExportRequest {
  listType: 'bible-to-hymns' | 'keywords-to-hymns' | 'full-concordance';
  format: ExportFormat;
  scope: ExportScope;
  options: ExportOptions;
}

type ExportFormat = 'csv' | 'xlsx' | 'html' | 'pdf';

interface ExportScope {
  // For Bible-to-Hymns
  bibleBooks?: string[];
  chapters?: { book: string; chapters: number[] }[];
  verseRanges?: BibleRange[];

  // For Keywords-to-Hymns
  keywords?: string[];
  keywordCategories?: string[];

  // For both
  hymnbooks?: string[];        // Filter to specific hymnbooks
  minRelevance?: number;       // Minimum relevance score
}

interface ExportOptions {
  // CSV options
  delimiter?: ',' | ';' | '\t';
  encoding?: 'utf-8' | 'utf-16' | 'iso-8859-1';
  includeHeader?: boolean;

  // Excel options
  sheetPerBook?: boolean;      // Separate sheet per Bible book
  includeFilters?: boolean;
  freezeHeader?: boolean;

  // HTML options
  includeSearch?: boolean;     // Embedded search functionality
  includeStyles?: boolean;     // Embedded CSS
  printOptimized?: boolean;

  // PDF options
  pageSize?: 'A4' | 'Letter';
  orientation?: 'portrait' | 'landscape';
  includeTOC?: boolean;

  // General
  locale?: 'de-DE' | 'en-US';
  dateFormat?: string;
}
```

#### 2. Data Stream Generator

```typescript
interface ExportRow {
  // Common fields
  hymnId: string;
  hymnbook: string;
  hymnNumber: number;
  hymnTitle: string;

  // Bible reference fields
  bibleRef?: string;
  book?: string;
  chapter?: number;
  verse?: number;
  verseText?: string;

  // Keyword fields
  keyword?: string;
  keywordCategory?: string;
  matchType?: 'exact' | 'semantic' | 'reference';

  // Metadata
  relevanceScore?: number;
  stanzaNumber?: number;
  lineText?: string;
}

class ExportDataStream {
  private chunkSize = 1000;

  async *generateRows(request: ExportRequest): AsyncGenerator<ExportRow[]> {
    const { listType, scope } = request;

    switch (listType) {
      case 'bible-to-hymns':
        yield* this.generateBibleToHymnsRows(scope);
        break;
      case 'keywords-to-hymns':
        yield* this.generateKeywordsToHymnsRows(scope);
        break;
      case 'full-concordance':
        yield* this.generateFullConcordanceRows(scope);
        break;
    }
  }

  private async *generateBibleToHymnsRows(
    scope: ExportScope
  ): AsyncGenerator<ExportRow[]> {
    const books = scope.bibleBooks || await this.getAllBibleBooks();

    for (const book of books) {
      const chapters = scope.chapters?.find(c => c.book === book)?.chapters
        || await this.getChaptersForBook(book);

      for (const chapter of chapters) {
        const verses = await this.getVersesForChapter(book, chapter);
        const chunk: ExportRow[] = [];

        for (const verse of verses) {
          const hymns = await this.concordanceRepo.findHymnsByVerse(
            book, chapter, verse.number
          );

          for (const hymn of hymns) {
            chunk.push({
              bibleRef: `${book} ${chapter}:${verse.number}`,
              book,
              chapter,
              verse: verse.number,
              verseText: verse.text,
              hymnId: hymn.id,
              hymnbook: hymn.hymnbookId,
              hymnNumber: hymn.number,
              hymnTitle: hymn.title,
              relevanceScore: hymn.relevance
            });
          }

          if (chunk.length >= this.chunkSize) {
            yield chunk.splice(0, this.chunkSize);
          }
        }

        if (chunk.length > 0) {
          yield chunk;
        }
      }
    }
  }
}
```

#### 3. Format Generators

**CSV Generator:**

```typescript
class CSVGenerator implements FormatGenerator {
  generate(rows: ExportRow[], options: ExportOptions): string {
    const delimiter = options.delimiter || ';';  // German Excel default
    const lines: string[] = [];

    if (options.includeHeader !== false) {
      lines.push(this.generateHeader(rows[0], delimiter));
    }

    for (const row of rows) {
      lines.push(this.generateRow(row, delimiter));
    }

    return lines.join('\r\n');  // Windows line endings for Excel
  }

  private escapeField(value: string | number | undefined, delimiter: string): string {
    if (value === undefined) return '';

    const str = String(value);

    // Escape if contains delimiter, quotes, or newlines
    if (str.includes(delimiter) || str.includes('"') || str.includes('\n')) {
      return `"${str.replace(/"/g, '""')}"`;
    }

    return str;
  }

  private generateHeader(sampleRow: ExportRow, delimiter: string): string {
    const headers = this.getColumnOrder(sampleRow);
    return headers.map(h => this.escapeField(h, delimiter)).join(delimiter);
  }

  private generateRow(row: ExportRow, delimiter: string): string {
    const columns = this.getColumnOrder(row);
    return columns
      .map(col => this.escapeField(row[col as keyof ExportRow], delimiter))
      .join(delimiter);
  }
}
```

**Excel Generator (using SheetJS):**

```typescript
import * as XLSX from 'xlsx';

class ExcelGenerator implements FormatGenerator {
  async generate(
    dataStream: AsyncGenerator<ExportRow[]>,
    options: ExportOptions
  ): Promise<ArrayBuffer> {
    const workbook = XLSX.utils.book_new();

    if (options.sheetPerBook) {
      await this.generateMultiSheetWorkbook(workbook, dataStream, options);
    } else {
      await this.generateSingleSheetWorkbook(workbook, dataStream, options);
    }

    return XLSX.write(workbook, { type: 'array', bookType: 'xlsx' });
  }

  private async generateSingleSheetWorkbook(
    workbook: XLSX.WorkBook,
    dataStream: AsyncGenerator<ExportRow[]>,
    options: ExportOptions
  ): Promise<void> {
    const allRows: ExportRow[] = [];

    for await (const chunk of dataStream) {
      allRows.push(...chunk);
    }

    const worksheet = XLSX.utils.json_to_sheet(allRows);

    // Apply formatting
    this.applyFormatting(worksheet, options);

    XLSX.utils.book_append_sheet(workbook, worksheet, 'Konkordanz');
  }

  private applyFormatting(
    worksheet: XLSX.WorkSheet,
    options: ExportOptions
  ): void {
    if (options.freezeHeader) {
      worksheet['!freeze'] = { xSplit: 0, ySplit: 1 };
    }

    if (options.includeFilters) {
      const range = XLSX.utils.decode_range(worksheet['!ref'] || 'A1');
      worksheet['!autofilter'] = { ref: XLSX.utils.encode_range(range) };
    }

    // Set column widths
    worksheet['!cols'] = [
      { wch: 15 },  // Bible reference
      { wch: 10 },  // Hymn number
      { wch: 40 },  // Hymn title
      { wch: 50 },  // Verse text
    ];
  }
}
```

**Standalone HTML Generator:**

```typescript
class HTMLGenerator implements FormatGenerator {
  async generate(
    dataStream: AsyncGenerator<ExportRow[]>,
    options: ExportOptions,
    metadata: ExportMetadata
  ): Promise<string> {
    const allRows: ExportRow[] = [];

    for await (const chunk of dataStream) {
      allRows.push(...chunk);
    }

    return this.buildHTML(allRows, options, metadata);
  }

  private buildHTML(
    rows: ExportRow[],
    options: ExportOptions,
    metadata: ExportMetadata
  ): string {
    const styles = options.includeStyles !== false
      ? this.getEmbeddedStyles(options)
      : '';

    const searchScript = options.includeSearch
      ? this.getSearchScript()
      : '';

    return `<!DOCTYPE html>
<html lang="de">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>${metadata.title}</title>
  ${styles}
</head>
<body>
  <header>
    <h1>${metadata.title}</h1>
    <p class="meta">
      Erstellt: ${new Date().toLocaleDateString('de-DE')}<br>
      Eintraege: ${rows.length}
    </p>
    ${options.includeSearch ? this.getSearchBox() : ''}
  </header>

  <main>
    ${this.buildTable(rows, options)}
  </main>

  <footer>
    <p>Generiert mit LiederKonkordanz</p>
  </footer>

  ${searchScript}
</body>
</html>`;
  }

  private getEmbeddedStyles(options: ExportOptions): string {
    const printStyles = options.printOptimized ? `
      @media print {
        .no-print { display: none; }
        table { page-break-inside: auto; }
        tr { page-break-inside: avoid; }
        thead { display: table-header-group; }
      }
    ` : '';

    return `<style>
      :root {
        --primary: #2c3e50;
        --secondary: #7f8c8d;
        --border: #ecf0f1;
      }

      body {
        font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
        max-width: 1200px;
        margin: 0 auto;
        padding: 2rem;
        line-height: 1.6;
      }

      table {
        width: 100%;
        border-collapse: collapse;
        margin: 1rem 0;
      }

      th, td {
        padding: 0.75rem;
        text-align: left;
        border-bottom: 1px solid var(--border);
      }

      th {
        background: var(--primary);
        color: white;
        position: sticky;
        top: 0;
      }

      tr:hover {
        background: #f8f9fa;
      }

      .search-box {
        margin: 1rem 0;
        padding: 0.5rem;
        width: 100%;
        max-width: 400px;
        font-size: 1rem;
        border: 2px solid var(--border);
        border-radius: 4px;
      }

      ${printStyles}
    </style>`;
  }

  private getSearchScript(): string {
    return `<script>
      document.getElementById('search').addEventListener('input', function(e) {
        const query = e.target.value.toLowerCase();
        const rows = document.querySelectorAll('tbody tr');

        rows.forEach(row => {
          const text = row.textContent.toLowerCase();
          row.style.display = text.includes(query) ? '' : 'none';
        });
      });
    </script>`;
  }

  private getSearchBox(): string {
    return `
      <input
        type="search"
        id="search"
        class="search-box no-print"
        placeholder="Suchen..."
        aria-label="Tabelle durchsuchen"
      >
    `;
  }

  private buildTable(rows: ExportRow[], options: ExportOptions): string {
    const columns = this.determineColumns(rows[0]);

    const thead = `<thead><tr>
      ${columns.map(col => `<th>${this.getColumnLabel(col)}</th>`).join('')}
    </tr></thead>`;

    const tbody = `<tbody>
      ${rows.map(row => `<tr>
        ${columns.map(col => `<td>${this.formatCell(row[col as keyof ExportRow])}</td>`).join('')}
      </tr>`).join('')}
    </tbody>`;

    return `<table>${thead}${tbody}</table>`;
  }

  private getColumnLabel(column: string): string {
    const labels: Record<string, string> = {
      bibleRef: 'Bibelstelle',
      hymnbook: 'Gesangbuch',
      hymnNumber: 'Nummer',
      hymnTitle: 'Liedtitel',
      verseText: 'Bibeltext',
      keyword: 'Stichwort',
      relevanceScore: 'Relevanz'
    };
    return labels[column] || column;
  }
}
```

**PDF Generator (using jsPDF):**

```typescript
import { jsPDF } from 'jspdf';
import 'jspdf-autotable';

class PDFGenerator implements FormatGenerator {
  async generate(
    dataStream: AsyncGenerator<ExportRow[]>,
    options: ExportOptions,
    metadata: ExportMetadata
  ): Promise<ArrayBuffer> {
    const allRows: ExportRow[] = [];

    for await (const chunk of dataStream) {
      allRows.push(...chunk);
    }

    const doc = new jsPDF({
      orientation: options.orientation || 'portrait',
      unit: 'mm',
      format: options.pageSize || 'A4'
    });

    // Add title
    doc.setFontSize(18);
    doc.text(metadata.title, 14, 20);

    // Add metadata
    doc.setFontSize(10);
    doc.text(`Erstellt: ${new Date().toLocaleDateString('de-DE')}`, 14, 28);

    // Add table
    const columns = this.determineColumns(allRows[0]);
    const tableData = allRows.map(row =>
      columns.map(col => String(row[col as keyof ExportRow] || ''))
    );

    (doc as any).autoTable({
      head: [columns.map(col => this.getColumnLabel(col))],
      body: tableData,
      startY: 35,
      styles: {
        fontSize: 9,
        cellPadding: 2
      },
      headStyles: {
        fillColor: [44, 62, 80]
      },
      didDrawPage: (data: any) => {
        // Add page numbers
        doc.setFontSize(8);
        doc.text(
          `Seite ${doc.internal.getNumberOfPages()}`,
          doc.internal.pageSize.getWidth() - 20,
          doc.internal.pageSize.getHeight() - 10
        );
      }
    });

    // Generate table of contents if requested
    if (options.includeTOC) {
      this.addTableOfContents(doc, allRows);
    }

    return doc.output('arraybuffer');
  }
}
```

#### 4. Export Orchestrator

```typescript
class ExportOrchestrator {
  constructor(
    private dataStream: ExportDataStream,
    private generators: Map<ExportFormat, FormatGenerator>
  ) {}

  async export(request: ExportRequest): Promise<ExportResult> {
    // Validate request
    this.validateRequest(request);

    // Get appropriate generator
    const generator = this.generators.get(request.format);
    if (!generator) {
      throw new Error(`Unsupported format: ${request.format}`);
    }

    // Create progress tracker
    const progress = new ExportProgress();

    // Generate data stream
    const stream = this.dataStream.generateRows(request);

    // Generate file in Web Worker for large exports
    const result = await this.runInWorker(generator, stream, request, progress);

    // Create downloadable blob
    const blob = this.createBlob(result, request.format);
    const filename = this.generateFilename(request);

    return {
      blob,
      filename,
      size: blob.size,
      rowCount: progress.rowCount
    };
  }

  private createBlob(data: string | ArrayBuffer, format: ExportFormat): Blob {
    const mimeTypes: Record<ExportFormat, string> = {
      csv: 'text/csv;charset=utf-8',
      xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      html: 'text/html;charset=utf-8',
      pdf: 'application/pdf'
    };

    // Add BOM for CSV to help Excel recognize UTF-8
    if (format === 'csv' && typeof data === 'string') {
      const bom = '\uFEFF';
      data = bom + data;
    }

    return new Blob([data], { type: mimeTypes[format] });
  }

  private generateFilename(request: ExportRequest): string {
    const date = new Date().toISOString().split('T')[0];
    const type = request.listType.replace(/-/g, '_');
    const ext = request.format;

    return `liederkonkordanz_${type}_${date}.${ext}`;
  }
}
```

#### 5. Download Handler

```typescript
class DownloadHandler {
  download(result: ExportResult): void {
    const url = URL.createObjectURL(result.blob);

    const link = document.createElement('a');
    link.href = url;
    link.download = result.filename;
    link.style.display = 'none';

    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);

    // Clean up blob URL
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }
}
```

## Consequences

### Positive

1. **Offline Capable**: All generation happens client-side
2. **Memory Efficient**: Streaming prevents memory exhaustion for large exports
3. **Format Flexibility**: Easy to add new formats
4. **User Control**: Rich options for customization
5. **Professional Output**: Formatted, styled exports

### Negative

1. **Library Size**: PDF and Excel libraries add to bundle
2. **Processing Time**: Large exports may take several seconds
3. **Browser Memory**: Very large exports may still strain memory
4. **Limited PDF Styling**: jsPDF has limitations vs. server-side PDF generation

### Mitigations

- Lazy-load format libraries
- Show progress indicators
- Offer "simple" mode for basic exports
- Consider server-side generation for extreme cases (optional online mode)

## Alternatives Considered

### Server-Side Generation

**Pros:**
- More powerful PDF libraries
- No client memory constraints
- Faster for very large exports

**Cons:**
- Requires server infrastructure
- Not offline capable
- Latency and bandwidth costs

**Why Rejected:** Conflicts with offline-first requirement.

### Web Assembly PDF Generator (libharu)

**Pros:**
- More powerful than jsPDF
- Better typography

**Cons:**
- Large WASM bundle
- Complex setup

**Why Rejected:** jsPDF is sufficient for our needs.

### Print-to-PDF Browser Feature

**Pros:**
- No library needed
- Native quality

**Cons:**
- User must know to print
- Can't automate or customize
- Not truly exportable

**Why Rejected:** Poor UX, not a true export.

## Implementation Notes

### Web Worker Usage

```typescript
// export.worker.ts
self.onmessage = async (event) => {
  const { type, data, options } = event.data;

  try {
    let result;

    switch (type) {
      case 'csv':
        result = new CSVGenerator().generate(data, options);
        break;
      case 'xlsx':
        result = await new ExcelGenerator().generate(data, options);
        break;
      // ... other formats
    }

    self.postMessage({ success: true, result });
  } catch (error) {
    self.postMessage({ success: false, error: error.message });
  }
};
```

### Progress Reporting

```typescript
interface ExportProgress {
  phase: 'loading' | 'processing' | 'generating' | 'complete';
  rowsProcessed: number;
  totalRows: number;
  bytesGenerated: number;
  estimatedTimeRemaining: number;
}
```

## References

- SheetJS (xlsx) Documentation
- jsPDF Documentation
- RFC 4180 (CSV format specification)
