# ADR-007: Export Format Specification

## Status
**Accepted**

## Date
2026-01-24

## Context

The LiederKonkordanz application requires compact, machine-readable export formats that follow German conventions for Bible references and hymn citations. These exports serve two primary use cases:

### Use Cases

1. **Format A - Bible Verse to Hymns List**: Researchers need to quickly look up which hymns reference specific Bible verses
2. **Format B - Keyword Concordance List**: Researchers need to find hymns associated with theological keywords/themes

### Requirements

1. **Compact Format**: Minimize file size while maintaining readability
2. **German Conventions**: Use German Bible book abbreviations and chapter:verse notation
3. **Multi-Hymnbook Support**: Reference multiple hymnbooks (Wolgagesangbuch, Liederschatz, etc.)
4. **Stanza Precision**: Indicate specific stanza numbers for precise references
5. **Plain Text Compatible**: Work in simple text editors and version control
6. **Parseable**: Machine-readable for further processing
7. **Offline Generation**: Generate entirely client-side

### German Bible Reference Conventions

German Bible references use different conventions than English:

| English | German |
|---------|--------|
| Gen 1:1 | 1.Mos.1,1 |
| John 3:16 | Joh.3,16 |
| Matt 28:19 | Mt.28,19 |
| Psalm 23:1 | Ps.23,1 |
| 1 Cor 13:4 | 1.Kor.13,4 |

- **Comma** separates chapter from verse (not colon)
- **Period** after book abbreviation
- **Numbered books** use format like "1.Mos" (1. Mose)

## Decision

**We will implement two compact plain-text export formats with German conventions, supporting both text file (.txt) and Markdown (.md) output.**

### Format A: Complete Bible Verse List (Bibelstellenverzeichnis)

Maps Bible verses to hymn references.

#### Specification

```
<BibleRef>: <HymnRef>[|<HymnRef>...]
```

Where:
- `<BibleRef>` = `<BookAbbrev>.<Chapter>,<Verse>[-<EndVerse>]`
- `<HymnRef>` = `<HymnbookCode><Number>,<Stanza>`
- Multiple hymn refs separated by `|`

#### Complete Example

```
# Bibelstellenverzeichnis - LiederKonkordanz
# Erstellt: 2026-01-24
# Format: Bibelstelle: Gesangbuch+Liednummer,Strophe

1.Mos.1,1: WGB55,3|WGB11,3|LS2,4
1.Mos.1,2: WGB543,2|LS1005,1
1.Mos.1,3: WGB12,1
1.Mos.1,26-27: WGB88,2|WGB90,1|LS45,3
1.Mos.2,7: WGB123,4|LS67,2
...
Joh.3,16: WGB42,3|WGB156,1|LS12,2|LS89,4
Joh.3,17: WGB42,4
Joh.14,6: WGB77,1|WGB201,2|LS33,1|LS156,3
...
Offb.22,20: WGB999,7|LS500,5
```

#### Header Format

```
# Bibelstellenverzeichnis - LiederKonkordanz
# Erstellt: <YYYY-MM-DD>
# Gesangbuecher: WGB=Wolgagesangbuch, LS=Liederschatz[, ...]
# Format: Bibelstelle: Gesangbuch+Liednummer,Strophe
# Eintraege: <count>

```

### Format B: Complete Keyword Concordance List (Stichwortverzeichnis)

Maps theological keywords to hymn references.

#### Specification

```
<Keyword>: <HymnRef>[|<HymnRef>...]
```

Where:
- `<Keyword>` = German keyword/theme (capitalized)
- `<HymnRef>` = `<HymnbookCode><Number>,<Stanza>`
- Multiple hymn refs separated by `|`

#### Complete Example

```
# Stichwortverzeichnis - LiederKonkordanz
# Erstellt: 2026-01-24
# Format: Stichwort: Gesangbuch+Liednummer,Strophe

Abendmahl: WGB112,1|WGB113,2|WGB114,1|LS201,3|LS202,1
Advent: WGB1,1|WGB2,1|WGB3,1|LS1,1|LS2,1
Auferstehung: WGB78,1|WGB79,1|WGB80,2|LS145,1|LS146,3
...
Glaube: WGB15,3|WGB77,2|LS12,1|LS45,2|LS88,3
Gnade: WGB33,1|WGB156,2|LS67,1|LS123,4
Hoffnung: WGB33,1|LS45,2|LS67,3|LS89,1
...
Liebe: WGB22,1|WGB156,1|LS88,2|LS201,4
...
Zuversicht: WGB445,1|WGB446,3|LS300,2
```

#### Header Format

```
# Stichwortverzeichnis - LiederKonkordanz
# Erstellt: <YYYY-MM-DD>
# Gesangbuecher: WGB=Wolgagesangbuch, LS=Liederschatz[, ...]
# Format: Stichwort: Gesangbuch+Liednummer,Strophe
# Eintraege: <count>

```

### Hymnbook Codes

| Code | Full Name | Description |
|------|-----------|-------------|
| WGB | Wolgagesangbuch | Volga German hymnal |
| LS | Liederschatz | Hymn treasury |
| EGB | Evangelisches Gesangbuch | Protestant hymnal |
| GL | Gotteslob | Catholic hymnal |
| MB | Mennonitisches Gesangbuch | Mennonite hymnal |

### German Bible Book Abbreviations

#### Old Testament (Altes Testament)

| Abbreviation | German Name | English |
|--------------|-------------|---------|
| 1.Mos | 1. Mose (Genesis) | Genesis |
| 2.Mos | 2. Mose (Exodus) | Exodus |
| 3.Mos | 3. Mose (Levitikus) | Leviticus |
| 4.Mos | 4. Mose (Numeri) | Numbers |
| 5.Mos | 5. Mose (Deuteronomium) | Deuteronomy |
| Jos | Josua | Joshua |
| Ri | Richter | Judges |
| Rut | Rut | Ruth |
| 1.Sam | 1. Samuel | 1 Samuel |
| 2.Sam | 2. Samuel | 2 Samuel |
| 1.Koen | 1. Koenige | 1 Kings |
| 2.Koen | 2. Koenige | 2 Kings |
| 1.Chr | 1. Chronik | 1 Chronicles |
| 2.Chr | 2. Chronik | 2 Chronicles |
| Esr | Esra | Ezra |
| Neh | Nehemia | Nehemiah |
| Est | Ester | Esther |
| Hiob | Hiob | Job |
| Ps | Psalm | Psalms |
| Spr | Sprueche | Proverbs |
| Pred | Prediger | Ecclesiastes |
| Hld | Hohelied | Song of Solomon |
| Jes | Jesaja | Isaiah |
| Jer | Jeremia | Jeremiah |
| Kla | Klagelieder | Lamentations |
| Hes | Hesekiel | Ezekiel |
| Dan | Daniel | Daniel |
| Hos | Hosea | Hosea |
| Joel | Joel | Joel |
| Am | Amos | Amos |
| Ob | Obadja | Obadiah |
| Jona | Jona | Jonah |
| Mi | Micha | Micah |
| Nah | Nahum | Nahum |
| Hab | Habakuk | Habakkuk |
| Zef | Zefanja | Zephaniah |
| Hag | Haggai | Haggai |
| Sach | Sacharja | Zechariah |
| Mal | Maleachi | Malachi |

#### New Testament (Neues Testament)

| Abbreviation | German Name | English |
|--------------|-------------|---------|
| Mt | Matthaeus | Matthew |
| Mk | Markus | Mark |
| Lk | Lukas | Luke |
| Joh | Johannes | John |
| Apg | Apostelgeschichte | Acts |
| Roem | Roemer | Romans |
| 1.Kor | 1. Korinther | 1 Corinthians |
| 2.Kor | 2. Korinther | 2 Corinthians |
| Gal | Galater | Galatians |
| Eph | Epheser | Ephesians |
| Phil | Philipper | Philippians |
| Kol | Kolosser | Colossians |
| 1.Thess | 1. Thessalonicher | 1 Thessalonians |
| 2.Thess | 2. Thessalonicher | 2 Thessalonians |
| 1.Tim | 1. Timotheus | 1 Timothy |
| 2.Tim | 2. Timotheus | 2 Timothy |
| Tit | Titus | Titus |
| Phlm | Philemon | Philemon |
| Hebr | Hebraeer | Hebrews |
| Jak | Jakobus | James |
| 1.Petr | 1. Petrus | 1 Peter |
| 2.Petr | 2. Petrus | 2 Peter |
| 1.Joh | 1. Johannes | 1 John |
| 2.Joh | 2. Johannes | 2 John |
| 3.Joh | 3. Johannes | 3 John |
| Jud | Judas | Jude |
| Offb | Offenbarung | Revelation |

### Implementation

#### TypeScript Types

```typescript
interface BibleReference {
  book: string;           // German abbreviation: "1.Mos", "Joh", etc.
  chapter: number;
  verse: number;
  endVerse?: number;      // For ranges like "1.Mos.1,26-27"
}

interface HymnReference {
  hymnbook: HymnbookCode;
  number: number;
  stanza: number;
}

type HymnbookCode = 'WGB' | 'LS' | 'EGB' | 'GL' | 'MB';

interface BibleVerseEntry {
  reference: BibleReference;
  hymns: HymnReference[];
}

interface KeywordEntry {
  keyword: string;
  hymns: HymnReference[];
}

interface ExportMetadata {
  title: string;
  createdAt: Date;
  hymnbooks: Map<HymnbookCode, string>;
  entryCount: number;
  format: 'bible-verses' | 'keywords';
}
```

#### Format Generator

```typescript
class CompactFormatGenerator {

  generateBibleVerseList(
    entries: BibleVerseEntry[],
    metadata: ExportMetadata
  ): string {
    const lines: string[] = [];

    // Header
    lines.push('# Bibelstellenverzeichnis - LiederKonkordanz');
    lines.push(`# Erstellt: ${this.formatDate(metadata.createdAt)}`);
    lines.push(`# Gesangbuecher: ${this.formatHymnbookLegend(metadata.hymnbooks)}`);
    lines.push('# Format: Bibelstelle: Gesangbuch+Liednummer,Strophe');
    lines.push(`# Eintraege: ${entries.length}`);
    lines.push('');

    // Sort entries by Bible order
    const sorted = this.sortBibleOrder(entries);

    // Generate entries
    for (const entry of sorted) {
      const ref = this.formatBibleRef(entry.reference);
      const hymns = entry.hymns
        .map(h => this.formatHymnRef(h))
        .join('|');
      lines.push(`${ref}: ${hymns}`);
    }

    return lines.join('\n');
  }

  generateKeywordList(
    entries: KeywordEntry[],
    metadata: ExportMetadata
  ): string {
    const lines: string[] = [];

    // Header
    lines.push('# Stichwortverzeichnis - LiederKonkordanz');
    lines.push(`# Erstellt: ${this.formatDate(metadata.createdAt)}`);
    lines.push(`# Gesangbuecher: ${this.formatHymnbookLegend(metadata.hymnbooks)}`);
    lines.push('# Format: Stichwort: Gesangbuch+Liednummer,Strophe');
    lines.push(`# Eintraege: ${entries.length}`);
    lines.push('');

    // Sort entries alphabetically
    const sorted = [...entries].sort((a, b) =>
      a.keyword.localeCompare(b.keyword, 'de')
    );

    // Generate entries
    for (const entry of sorted) {
      const hymns = entry.hymns
        .map(h => this.formatHymnRef(h))
        .join('|');
      lines.push(`${entry.keyword}: ${hymns}`);
    }

    return lines.join('\n');
  }

  private formatBibleRef(ref: BibleReference): string {
    const base = `${ref.book}.${ref.chapter},${ref.verse}`;
    if (ref.endVerse && ref.endVerse !== ref.verse) {
      return `${base}-${ref.endVerse}`;
    }
    return base;
  }

  private formatHymnRef(ref: HymnReference): string {
    return `${ref.hymnbook}${ref.number},${ref.stanza}`;
  }

  private formatHymnbookLegend(
    hymnbooks: Map<HymnbookCode, string>
  ): string {
    return Array.from(hymnbooks.entries())
      .map(([code, name]) => `${code}=${name}`)
      .join(', ');
  }

  private formatDate(date: Date): string {
    return date.toISOString().split('T')[0];
  }

  private sortBibleOrder(entries: BibleVerseEntry[]): BibleVerseEntry[] {
    const bookOrder = this.getBibleBookOrder();

    return [...entries].sort((a, b) => {
      const bookA = bookOrder.indexOf(a.reference.book);
      const bookB = bookOrder.indexOf(b.reference.book);

      if (bookA !== bookB) return bookA - bookB;
      if (a.reference.chapter !== b.reference.chapter) {
        return a.reference.chapter - b.reference.chapter;
      }
      return a.reference.verse - b.reference.verse;
    });
  }

  private getBibleBookOrder(): string[] {
    return [
      // Old Testament
      '1.Mos', '2.Mos', '3.Mos', '4.Mos', '5.Mos',
      'Jos', 'Ri', 'Rut', '1.Sam', '2.Sam',
      '1.Koen', '2.Koen', '1.Chr', '2.Chr',
      'Esr', 'Neh', 'Est', 'Hiob', 'Ps', 'Spr',
      'Pred', 'Hld', 'Jes', 'Jer', 'Kla', 'Hes',
      'Dan', 'Hos', 'Joel', 'Am', 'Ob', 'Jona',
      'Mi', 'Nah', 'Hab', 'Zef', 'Hag', 'Sach', 'Mal',
      // New Testament
      'Mt', 'Mk', 'Lk', 'Joh', 'Apg',
      'Roem', '1.Kor', '2.Kor', 'Gal', 'Eph',
      'Phil', 'Kol', '1.Thess', '2.Thess',
      '1.Tim', '2.Tim', 'Tit', 'Phlm', 'Hebr',
      'Jak', '1.Petr', '2.Petr',
      '1.Joh', '2.Joh', '3.Joh', 'Jud', 'Offb'
    ];
  }
}
```

#### Parser for Import

```typescript
class CompactFormatParser {

  parseBibleVerseList(content: string): BibleVerseEntry[] {
    const lines = content.split('\n');
    const entries: BibleVerseEntry[] = [];

    for (const line of lines) {
      // Skip headers and empty lines
      if (line.startsWith('#') || line.trim() === '') {
        continue;
      }

      const [refPart, hymnsPart] = line.split(': ');
      if (!refPart || !hymnsPart) continue;

      const reference = this.parseBibleRef(refPart.trim());
      const hymns = hymnsPart.split('|').map(h => this.parseHymnRef(h.trim()));

      entries.push({ reference, hymns });
    }

    return entries;
  }

  parseKeywordList(content: string): KeywordEntry[] {
    const lines = content.split('\n');
    const entries: KeywordEntry[] = [];

    for (const line of lines) {
      if (line.startsWith('#') || line.trim() === '') {
        continue;
      }

      const colonIndex = line.indexOf(': ');
      if (colonIndex === -1) continue;

      const keyword = line.substring(0, colonIndex).trim();
      const hymnsPart = line.substring(colonIndex + 2);
      const hymns = hymnsPart.split('|').map(h => this.parseHymnRef(h.trim()));

      entries.push({ keyword, hymns });
    }

    return entries;
  }

  private parseBibleRef(ref: string): BibleReference {
    // Match patterns like "1.Mos.1,1" or "Joh.3,16" or "1.Mos.1,26-27"
    const match = ref.match(
      /^(\d\.)?([A-Za-z]+)\.(\d+),(\d+)(?:-(\d+))?$/
    );

    if (!match) {
      throw new Error(`Invalid Bible reference: ${ref}`);
    }

    const [, prefix, book, chapter, verse, endVerse] = match;

    return {
      book: prefix ? `${prefix}${book}` : book,
      chapter: parseInt(chapter, 10),
      verse: parseInt(verse, 10),
      endVerse: endVerse ? parseInt(endVerse, 10) : undefined
    };
  }

  private parseHymnRef(ref: string): HymnReference {
    // Match patterns like "WGB55,3" or "LS12,2"
    const match = ref.match(/^([A-Z]+)(\d+),(\d+)$/);

    if (!match) {
      throw new Error(`Invalid hymn reference: ${ref}`);
    }

    const [, hymnbook, number, stanza] = match;

    return {
      hymnbook: hymnbook as HymnbookCode,
      number: parseInt(number, 10),
      stanza: parseInt(stanza, 10)
    };
  }
}
```

### Markdown Output Option

For enhanced readability, offer Markdown format:

```markdown
# Bibelstellenverzeichnis

> LiederKonkordanz | Erstellt: 2026-01-24

## Legende
- **WGB** = Wolgagesangbuch
- **LS** = Liederschatz

---

## 1. Mose (Genesis)

| Bibelstelle | Lieder |
|-------------|--------|
| 1.Mos.1,1 | WGB55,3 \| WGB11,3 \| LS2,4 |
| 1.Mos.1,2 | WGB543,2 \| LS1005,1 |
| 1.Mos.1,26-27 | WGB88,2 \| WGB90,1 \| LS45,3 |

## Johannes

| Bibelstelle | Lieder |
|-------------|--------|
| Joh.3,16 | WGB42,3 \| WGB156,1 \| LS12,2 |
| Joh.14,6 | WGB77,1 \| WGB201,2 \| LS33,1 |
```

### Output Options

```typescript
interface CompactExportOptions {
  format: 'text' | 'markdown';
  includeHeader: boolean;
  groupByBook?: boolean;        // For Markdown: group by Bible book
  sortOrder: 'bible' | 'alpha'; // Bible canonical order or alphabetical
  hymnbookFilter?: HymnbookCode[]; // Only include specific hymnbooks
  encoding: 'utf-8' | 'utf-16';
}
```

## Consequences

### Positive

1. **Compact Size**: Minimal file size compared to CSV/Excel
2. **Human Readable**: Can be read and edited in any text editor
3. **Machine Parseable**: Simple regex parsing for programmatic use
4. **German Standard**: Follows German Bible citation conventions
5. **Version Control Friendly**: Plain text diffs well
6. **Offline Compatible**: No special libraries needed to generate

### Negative

1. **Limited Metadata**: Cannot include hymn titles or full text
2. **Learning Curve**: Users must understand the abbreviation system
3. **No Formatting**: Plain text lacks visual hierarchy
4. **Encoding Issues**: Must handle German characters carefully

### Mitigations

- Provide legend/header explaining abbreviations
- Offer Markdown format for better visual structure
- Include UTF-8 BOM for proper character handling
- Document format specification thoroughly

## Alternatives Considered

### JSON Format

**Pros:**
- Standard data interchange format
- Self-describing with nested structure
- Easy programmatic parsing

**Cons:**
- Verbose for simple lists
- Not human-readable for quick lookup
- Larger file size

**Why Rejected:** Compact plain text better suits researcher workflow.

### CSV with German Locale

**Pros:**
- Excel compatible
- Familiar format
- Structured columns

**Cons:**
- Cannot represent one-to-many (verse to hymns) elegantly
- Requires many rows for same verse
- German semicolon delimiter confusion

**Why Rejected:** Pipe-separated format is more compact for this use case.

### XML/TEI Format

**Pros:**
- Standard for scholarly texts
- Rich metadata support
- Validation possible

**Cons:**
- Very verbose
- Requires XML tooling
- Overkill for simple concordance

**Why Rejected:** Plain text is more practical for intended users.

## Implementation Notes

### File Naming Convention

```
liederkonkordanz_bibelstellen_<YYYY-MM-DD>.txt
liederkonkordanz_bibelstellen_<YYYY-MM-DD>.md
liederkonkordanz_stichworte_<YYYY-MM-DD>.txt
liederkonkordanz_stichworte_<YYYY-MM-DD>.md
```

### Character Encoding

Always use UTF-8 with BOM for Windows compatibility:

```typescript
function createExportBlob(content: string): Blob {
  const BOM = '\uFEFF';
  return new Blob([BOM + content], {
    type: 'text/plain;charset=utf-8'
  });
}
```

### Validation Rules

1. Bible book abbreviation must be in allowed list
2. Chapter and verse must be positive integers
3. Hymnbook code must be registered
4. Hymn number must be positive integer
5. Stanza number must be positive integer (1-based)

## References

- Deutsche Bibelgesellschaft - Standard Bible Abbreviations
- Luther 1912 Bible reference format
- RFC 2046 - Text media type
- Unicode BOM specification
