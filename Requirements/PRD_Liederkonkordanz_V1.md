# Product Requirements Document (PRD)
# LiederKonkordanz – Hymn Selection Tool

**Version:** 1.2
**Datum:** 2026-01-24
**Status:** Draft

### Changelog
| Version | Datum | Änderungen |
|---------|-------|------------|
| 1.2 | 2026-01-24 | Export-Format vereinfacht: Kompaktes Text/Markdown-Format statt CSV/HTML |
| 1.1 | 2026-01-23 | Initial draft |

---

## 1. Übersicht

### 1.1 Problemstellung
Bei der Vorbereitung von Gottesdiensten müssen passende Lieder zu Bibeltexten oder Themen aus drei verschiedenen Liederbüchern herausgesucht werden. Dieser Prozess ist zeitaufwändig und erfordert umfangreiche Kenntnis aller Liederbücher.

### 1.2 Lösung
Ein webbasiertes Tool, das automatisch semantische Verbindungen zwischen Bibelversen, Stichwörtern und Liedstrophen herstellt. Das Tool ermöglicht sowohl die Indexierung von neuen Liederbüchern, Live-Suche als auch den Export von Nachschlagelisten.

### 1.3 Zielgruppe
- Prediger und Gemeindeleiter
- Personen, die Gottesdienste vorbereiten

---

## 2. Datenquellen

### 2.1 Liederbücher (XML)
| Liederbuch | Datei | Struktur |
|------------|-------|----------|
| Gesangbuch (Wolgagesangbuch) | `resources/Gesangbuch.xml` | THEME → SONG (snr) → VERS (vnr) |
| Geistlicher Liederschatz | `resources/Liederschatz.xml` | THEME → SONG (snr, info, sauthor) → VERS (vnr) |

### 2.2 Bibel
| Quelle | Datei |
|--------|-------|
| Luther 1912 | `resources/SF_2022-02-27_GER_LUTH1912_(LUTHER_1912).xml` |
| Struktur | BIBLEBOOK (bname, bnumber) → CHAPTER (cnumber) → VERS (vnumber) |

### 2.3 Konkordanz
| Quelle | Datei |
|--------|-------|
| Luther 1912 Konkordanz | `resources/SF_2022-02-27_GER_LUTH1912-KOK_(DIE_LUTHERBIBEL_VON_1912_-_KONKORDANZ).xml` |

---

## 3. Funktionale Anforderungen

### 3.1 Hauptfunktionen

#### 3.1.1 Live-Suche
- **Input:** Bibelversangabe (z.B. "Johannes 3:16") oder Stichwort (z.B. "Erlösung")
- **Output:** Liste passender Lieder mit:
  - Liederbuch-Name
  - Liednummer
  - Strophe(n)
  - Relevanz-Score in Prozent (optional ein-/ausblendbar)
- **Anforderung:** Muss offline funktionieren (nach initialem Setup)

#### 3.1.2 Listen-Export

**Liste A – Bibelvers → Lieder**
| Spalte | Beschreibung |
|--------|--------------|
| Buch | Biblisches Buch (z.B. "Johannes") |
| Kapitel | Kapitelnummer |
| Vers | Versnummer |
| Gesangbuch | Nr, Strophe(n) |
| Liederschatz | Nr, Strophe(n) |


**Liste B – Stichwort → Lieder**
| Spalte | Beschreibung |
|--------|--------------|
| Stichwort | Aus Konkordanz |
| Gesangbuch | Nr, Strophe(n) |
| Liederschatz | Nr, Strophe(n) |

#### 3.1.3 Liederbuch-Import
Es soll möglich sein, neue Liederbücher im xml format hinzuzufügen (und indexieren zu lassen)

### 3.2 Matching-Algorithmus
- **Semantische Suche:** Verwendet Vektor-Embeddings (RuVector?) für thematische Ähnlichkeit 
- **Inkludiert wortbasierte Suche:** Identische Wörter haben höchste Ähnlichkeit
- Beispiel: "Lamm Gottes" findet:
  1. Exakt "Lamm Gottes" (höchster Score)
  2. "Gotteslamm", "Opferlamm" (hoher Score)
  3. Thematisch verwandte Texte über Erlösung (mittlerer Score)

### 3.3 Konfiguration
| Parameter | Beschreibung | Standard |
|-----------|--------------|----------|
| Anzahl Treffer | Maximale Treffer pro Liederbuch | 5 |
| Score anzeigen | Relevanz-Score ein/aus | Ein |
| Score-Schwellenwert | Minimum-Score für Treffer | 50% |

---

## 4. Export-Formate

### 4.1 Kompakt-Format (Text/Markdown)

**Liste A – Komplette Bibelvers-Konkordanz**
Format: `[Bibelstelle]: [Gesangbuch][Nr],[Strophe]|[weitere...]`

Beispiel:
```
1.Mos.1,1: WGB55,3|WGB11,3|LS2,4
1.Mos.1,2: WGB543,2|LS1005,1
Joh.3,16: WGB42,3|WGB156,1|LS12,2
Mt.5,3: WGB18,1|LS99,2
```

Abkürzungen:
- WGB = Wolgagesangbuch (Gesangbuch)
- LS = Liederschatz (Geistlicher Liederschatz)

**Liste B – Komplette Stichwort-Konkordanz**
Format: `[Stichwort]: [Gesangbuch][Nr],[Strophe]|[weitere...]`

Beispiel:
```
Liebe: WGB22,1|LS88,2
Glaube: WGB15,3|WGB77,2|LS12,1
Hoffnung: WGB33,1|LS45,2|LS67,3
Erlösung: WGB42,3|WGB78,2|LS12,2|LS45,4
```

### 4.2 Ausgabeformate
| Format | Beschreibung |
|--------|--------------|
| .txt | Reines Textformat, UTF-8 |
| .md | Markdown mit minimaler Formatierung |

### 4.3 Sortierung
- Liste A: Nach Bibelstelle (Buch, Kapitel, Vers)
- Liste B: Alphabetisch nach Stichwort

---

## 5. Nicht-funktionale Anforderungen

### 5.1 Performance
- Live-Suche: Ergebnisse in < 500ms
- Export: Vollständige Listen in < 30 Sekunden

### 5.2 Speicher
- Vektordatenbank: Geschätzt < 100 MB für alle Embeddings
- Offline-HTML: < 10 MB pro Liste

### 5.3 Kompatibilität
- Moderne Browser (Chrome, Firefox, Safari, Edge)
- Node.js für Setup-Skripte

---

## 7. Einschränkungen

### 7.1 Datenquellen
- Möglichkeit, neue Liederbücher hinzuzufügen
- Luther 1912 als einzige Bibelübersetzung

### 7.2 Sprachunterstützung
- Nur Deutsch

---

## 8. Benutzeroberfläche (Wireframe)

### 8.1 Hauptansicht

```
┌────────────────────────────────────────────────────────────────┐
│  LiederKonkordanz                              [Einstellungen] │
├────────────────────────────────────────────────────────────────┤
│                                                                │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │  Suche: [Johannes 3:16________________________] [Suchen] │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                │
│  Ergebnisse für "Johannes 3:16":                               │
│  ──────────────────────────────────────────────────────────    │
│                                                                │
│  📖 Gesangbuch                                                 │
│  ├── Nr. 42, Strophe 3 ..................... 94%               │
│  ├── Nr. 156, Strophe 1 .................... 87%               │
│  └── Nr. 78, Strophe 2 ..................... 72%               │
│                                                                │
│  📖 Liederschatz                                              │
│  ├── Nr. 12, Strophe 2 ..................... 91%               │
│  └── Nr. 45, Strophe 4 ..................... 68%               │
│                                                                │
├────────────────────────────────────────────────────────────────┤
│  [Export ]     [Import Liederbuch]                             │
└────────────────────────────────────────────────────────────────┘
```

### 8.2 Einstellungen

```
┌────────────────────────────────────────────────────────────────┐
│  Einstellungen                                        [Zurück] │
├────────────────────────────────────────────────────────────────┤
│                                                                │
│  Anzahl Treffer pro Liederbuch:  [5 ▼]                         │
│                                                                │
│  Relevanz-Score anzeigen:        [✓] Ja                        │
│                                                                │
│  Minimum-Score (%):              [50____]                      │
│                                                                │
│  ──────────────────────────────────────────────────────────    │
│                                                                │
│  Listen-Export:                                                │
│                                                                │
│  [Liste A exportieren (Bibelverse)]                            │
│  [Liste B exportieren (Stichwörter)]                           │
│                                                                │
│  Format: (•) Text (.txt)  ( ) Markdown (.md)                   │
│                                                                │
└────────────────────────────────────────────────────────────────┘
```

---

