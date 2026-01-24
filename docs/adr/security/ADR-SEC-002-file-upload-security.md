# ADR-SEC-002: File Upload Security

## Status
Accepted

## Date
2026-01-24

## Context

The LiederKonkordanz application allows users to upload XML files containing new hymnbooks. File uploads are a common attack vector that can lead to:
- Remote code execution via malicious file content
- Client-side denial of service
- Storage quota exhaustion
- Cross-site scripting through file content
- Data exfiltration through file parsing

As a client-side PWA, file processing occurs entirely in the browser, which limits some attack vectors but introduces others related to client-side resource exhaustion and XSS.

## Threat Model

### Attack Surface
| Vector | Risk Level | Description |
|--------|------------|-------------|
| Malicious File Content | HIGH | XML with XXE, XSS, or injection payloads |
| File Size DoS | HIGH | Extremely large files causing browser crash |
| Polyglot Files | MEDIUM | Files that are valid as multiple types |
| MIME Type Spoofing | MEDIUM | Non-XML files with XML extension |
| Storage Exhaustion | MEDIUM | Many uploads filling IndexedDB quota |
| Filename Injection | LOW | Special characters in filenames |

### Threat Actors
1. **Malicious User**: Intentionally uploads crafted files to exploit vulnerabilities
2. **Compromised Source**: User unknowingly uploads malicious file from untrusted source
3. **Automated Attack**: Bot attempting to exhaust client resources

### Attack Scenarios

#### Scenario 1: Oversized File Attack
```
Attacker uploads a 500MB XML file
├── Browser attempts to read entire file into memory
├── JavaScript heap exhausted
└── Browser tab crashes (DoS)
```

#### Scenario 2: Polyglot File Attack
```
Attacker uploads file that is both valid XML and contains JavaScript
├── File passes XML validation
├── Content stored in IndexedDB
├── When content displayed, JavaScript executes
└── XSS achieved
```

#### Scenario 3: Storage Exhaustion
```
Attacker uploads many files in quick succession
├── Each file stored in IndexedDB
├── IndexedDB quota exhausted
├── Application becomes unusable
└── User must clear site data to recover
```

## Decision

Implement a multi-layer file upload security system with validation at each stage.

### Implementation Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    File Input (<input type="file">)             │
│  - accept=".xml,application/xml,text/xml"                       │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                 Layer 1: File Metadata Validation               │
│  - File size check (max 10MB)                                   │
│  - Extension validation (.xml only)                             │
│  - MIME type check                                              │
│  - Filename sanitization                                        │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                 Layer 2: Content Type Detection                 │
│  - Magic number validation                                      │
│  - BOM detection and handling                                   │
│  - Encoding verification                                        │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                 Layer 3: Streaming Validation                   │
│  - Read file in chunks (prevent memory exhaustion)              │
│  - Validate XML well-formedness incrementally                   │
│  - Detect attack patterns during streaming                      │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                 Layer 4: Full Content Validation                │
│  - SecureXMLParser (see ADR-SEC-001)                            │
│  - Schema validation                                            │
│  - Content sanitization                                         │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                 Layer 5: Storage Quota Management               │
│  - Check available quota before storage                         │
│  - Rate limiting for uploads                                    │
│  - Deduplication check                                          │
└─────────────────────────────────────────────────────────────────┘
```

## Implementation Guidelines

### 1. File Upload Service

```typescript
// src/services/security/file-upload.service.ts

import { SecureXMLParser } from './xml-parser.service';
import { HYMNBOOK_SCHEMA } from '@/schemas/hymnbook.schema';

export interface UploadResult {
  success: boolean;
  error?: string;
  errorCode?: UploadErrorCode;
  data?: ParsedHymnbook;
}

export enum UploadErrorCode {
  FILE_TOO_LARGE = 'FILE_TOO_LARGE',
  INVALID_EXTENSION = 'INVALID_EXTENSION',
  INVALID_MIME_TYPE = 'INVALID_MIME_TYPE',
  INVALID_CONTENT_TYPE = 'INVALID_CONTENT_TYPE',
  MALFORMED_XML = 'MALFORMED_XML',
  SCHEMA_VALIDATION_FAILED = 'SCHEMA_VALIDATION_FAILED',
  STORAGE_QUOTA_EXCEEDED = 'STORAGE_QUOTA_EXCEEDED',
  RATE_LIMITED = 'RATE_LIMITED',
  DUPLICATE_FILE = 'DUPLICATE_FILE',
  FILENAME_INVALID = 'FILENAME_INVALID'
}

export class SecureFileUploadService {
  private static readonly MAX_FILE_SIZE = 10 * 1024 * 1024; // 10MB
  private static readonly ALLOWED_EXTENSIONS = ['.xml'];
  private static readonly ALLOWED_MIME_TYPES = [
    'application/xml',
    'text/xml',
    'application/x-xml'
  ];
  private static readonly XML_MAGIC_NUMBERS = [
    [0x3C, 0x3F, 0x78, 0x6D, 0x6C],  // <?xml
    [0xEF, 0xBB, 0xBF, 0x3C, 0x3F],  // UTF-8 BOM + <?
    [0xFE, 0xFF],                     // UTF-16 BE BOM
    [0xFF, 0xFE],                     // UTF-16 LE BOM
  ];

  private static readonly RATE_LIMIT = {
    maxUploads: 10,
    windowMs: 60000 // 1 minute
  };

  private static uploadHistory: number[] = [];
  private static processedHashes = new Set<string>();

  /**
   * Process an uploaded file with full security validation
   */
  public static async processUpload(file: File): Promise<UploadResult> {
    try {
      // Layer 1: File metadata validation
      const metadataResult = this.validateMetadata(file);
      if (!metadataResult.valid) {
        return {
          success: false,
          error: metadataResult.error,
          errorCode: metadataResult.errorCode
        };
      }

      // Rate limiting check
      const rateLimitResult = this.checkRateLimit();
      if (!rateLimitResult.valid) {
        return {
          success: false,
          error: 'Too many uploads. Please wait before uploading again.',
          errorCode: UploadErrorCode.RATE_LIMITED
        };
      }

      // Layer 2: Content type detection
      const contentTypeResult = await this.validateContentType(file);
      if (!contentTypeResult.valid) {
        return {
          success: false,
          error: contentTypeResult.error,
          errorCode: UploadErrorCode.INVALID_CONTENT_TYPE
        };
      }

      // Layer 3: Streaming validation (for large files)
      const streamResult = await this.streamValidation(file);
      if (!streamResult.valid) {
        return {
          success: false,
          error: streamResult.error,
          errorCode: UploadErrorCode.MALFORMED_XML
        };
      }

      // Check for duplicate
      const hash = await this.computeFileHash(file);
      if (this.processedHashes.has(hash)) {
        return {
          success: false,
          error: 'This file has already been uploaded.',
          errorCode: UploadErrorCode.DUPLICATE_FILE
        };
      }

      // Layer 4: Full content validation
      const content = await file.text();
      const parseResult = SecureXMLParser.parse(content, {
        schema: HYMNBOOK_SCHEMA
      });

      if (!parseResult.success) {
        return {
          success: false,
          error: parseResult.error,
          errorCode: parseResult.errorType === 'STRUCTURE_VALIDATION_FAILED'
            ? UploadErrorCode.SCHEMA_VALIDATION_FAILED
            : UploadErrorCode.MALFORMED_XML
        };
      }

      // Layer 5: Storage quota check
      const quotaResult = await this.checkStorageQuota(file.size);
      if (!quotaResult.valid) {
        return {
          success: false,
          error: quotaResult.error,
          errorCode: UploadErrorCode.STORAGE_QUOTA_EXCEEDED
        };
      }

      // Extract and validate hymnbook data
      const hymnbookData = this.extractHymnbookData(parseResult.document!);

      // Record successful upload
      this.processedHashes.add(hash);
      this.uploadHistory.push(Date.now());

      return {
        success: true,
        data: hymnbookData
      };
    } catch (error) {
      console.error('Upload processing error:', error);
      return {
        success: false,
        error: 'An unexpected error occurred while processing the file.',
        errorCode: UploadErrorCode.MALFORMED_XML
      };
    }
  }

  /**
   * Layer 1: Validate file metadata
   */
  private static validateMetadata(file: File): ValidationResult & { errorCode?: UploadErrorCode } {
    // Validate file size
    if (file.size > this.MAX_FILE_SIZE) {
      return {
        valid: false,
        error: `File size (${this.formatBytes(file.size)}) exceeds maximum allowed size (${this.formatBytes(this.MAX_FILE_SIZE)})`,
        errorCode: UploadErrorCode.FILE_TOO_LARGE
      };
    }

    if (file.size === 0) {
      return {
        valid: false,
        error: 'File is empty',
        errorCode: UploadErrorCode.MALFORMED_XML
      };
    }

    // Validate filename
    const sanitizedName = this.sanitizeFilename(file.name);
    if (!sanitizedName) {
      return {
        valid: false,
        error: 'Invalid filename',
        errorCode: UploadErrorCode.FILENAME_INVALID
      };
    }

    // Validate extension
    const extension = this.getFileExtension(file.name);
    if (!this.ALLOWED_EXTENSIONS.includes(extension.toLowerCase())) {
      return {
        valid: false,
        error: `Invalid file extension: ${extension}. Only .xml files are allowed.`,
        errorCode: UploadErrorCode.INVALID_EXTENSION
      };
    }

    // Validate MIME type (note: can be spoofed, so this is defense in depth)
    if (file.type && !this.ALLOWED_MIME_TYPES.includes(file.type)) {
      // Only warn, don't reject - MIME types can be unreliable
      console.warn(`Unexpected MIME type: ${file.type}`);
    }

    return { valid: true };
  }

  /**
   * Layer 2: Validate actual content type using magic numbers
   */
  private static async validateContentType(file: File): Promise<ValidationResult> {
    const headerSize = 16;
    const headerBytes = await this.readFileHeader(file, headerSize);

    // Check for XML magic numbers
    let isXML = false;
    for (const magic of this.XML_MAGIC_NUMBERS) {
      if (this.matchesMagicNumber(headerBytes, magic)) {
        isXML = true;
        break;
      }
    }

    // Also check for direct < character (common in XML without declaration)
    if (!isXML && headerBytes[0] === 0x3C) {
      // Check if it looks like XML (starts with < and contains >)
      const preview = await this.readFileHeader(file, 100);
      const text = new TextDecoder().decode(new Uint8Array(preview));
      if (text.includes('>') && (text.includes('<?xml') || text.includes('<'))) {
        isXML = true;
      }
    }

    if (!isXML) {
      return {
        valid: false,
        error: 'File does not appear to be a valid XML file'
      };
    }

    // Check for polyglot attacks (files that are valid as multiple types)
    const polyglotCheck = await this.checkForPolyglot(file);
    if (!polyglotCheck.valid) {
      return polyglotCheck;
    }

    return { valid: true };
  }

  /**
   * Check for polyglot file attacks
   */
  private static async checkForPolyglot(file: File): Promise<ValidationResult> {
    const headerBytes = await this.readFileHeader(file, 1024);
    const headerText = new TextDecoder().decode(new Uint8Array(headerBytes));

    // Check for JavaScript indicators
    const jsPatterns = [
      /^\s*function\s/,
      /^\s*var\s/,
      /^\s*let\s/,
      /^\s*const\s/,
      /^\s*class\s/,
      /^\s*import\s/,
      /^\s*export\s/,
      /^\s*module\.exports/,
    ];

    for (const pattern of jsPatterns) {
      if (pattern.test(headerText)) {
        return {
          valid: false,
          error: 'File appears to contain non-XML content'
        };
      }
    }

    // Check for HTML indicators that shouldn't be in XML data
    const htmlPatterns = [
      /<script[^>]*>/i,
      /<style[^>]*>/i,
      /<iframe[^>]*>/i,
      /<object[^>]*>/i,
      /<embed[^>]*>/i,
      /on\w+\s*=/i,  // Event handlers
    ];

    for (const pattern of htmlPatterns) {
      if (pattern.test(headerText)) {
        return {
          valid: false,
          error: 'File contains potentially dangerous HTML elements'
        };
      }
    }

    return { valid: true };
  }

  /**
   * Layer 3: Stream validation for large files
   */
  private static async streamValidation(file: File): Promise<ValidationResult> {
    const CHUNK_SIZE = 64 * 1024; // 64KB chunks

    let position = 0;
    let depth = 0;
    let maxDepth = 0;
    let inTag = false;
    let tagBuffer = '';

    while (position < file.size) {
      const chunk = await this.readFileChunk(file, position, CHUNK_SIZE);
      const text = new TextDecoder().decode(chunk);

      for (const char of text) {
        if (char === '<') {
          inTag = true;
          tagBuffer = '<';
        } else if (char === '>') {
          inTag = false;
          tagBuffer += '>';

          // Check tag type
          if (tagBuffer.startsWith('</')) {
            depth--;
            if (depth < 0) {
              return {
                valid: false,
                error: 'Malformed XML: closing tag without opening tag'
              };
            }
          } else if (!tagBuffer.startsWith('<?') &&
                     !tagBuffer.startsWith('<!') &&
                     !tagBuffer.endsWith('/>')) {
            depth++;
            maxDepth = Math.max(maxDepth, depth);

            if (maxDepth > 50) {
              return {
                valid: false,
                error: 'XML nesting depth exceeds maximum allowed'
              };
            }
          }

          tagBuffer = '';
        } else if (inTag) {
          tagBuffer += char;

          // Prevent buffer overflow attack
          if (tagBuffer.length > 100000) {
            return {
              valid: false,
              error: 'Malformed XML: tag exceeds maximum length'
            };
          }
        }
      }

      position += chunk.byteLength;
    }

    return { valid: true };
  }

  /**
   * Layer 5: Check storage quota
   */
  private static async checkStorageQuota(additionalBytes: number): Promise<ValidationResult> {
    if ('storage' in navigator && 'estimate' in navigator.storage) {
      try {
        const estimate = await navigator.storage.estimate();
        const available = (estimate.quota || 0) - (estimate.usage || 0);

        // Require at least 10MB buffer beyond the file size
        const requiredSpace = additionalBytes + (10 * 1024 * 1024);

        if (available < requiredSpace) {
          return {
            valid: false,
            error: `Insufficient storage space. Available: ${this.formatBytes(available)}, Required: ${this.formatBytes(requiredSpace)}`
          };
        }
      } catch (error) {
        console.warn('Could not check storage quota:', error);
        // Continue if quota check fails - let the actual storage operation fail if needed
      }
    }

    return { valid: true };
  }

  /**
   * Rate limiting check
   */
  private static checkRateLimit(): ValidationResult {
    const now = Date.now();
    const windowStart = now - this.RATE_LIMIT.windowMs;

    // Remove old entries
    this.uploadHistory = this.uploadHistory.filter(t => t > windowStart);

    if (this.uploadHistory.length >= this.RATE_LIMIT.maxUploads) {
      return {
        valid: false,
        error: `Rate limit exceeded. Maximum ${this.RATE_LIMIT.maxUploads} uploads per minute.`
      };
    }

    return { valid: true };
  }

  /**
   * Compute SHA-256 hash of file for deduplication
   */
  private static async computeFileHash(file: File): Promise<string> {
    const buffer = await file.arrayBuffer();
    const hashBuffer = await crypto.subtle.digest('SHA-256', buffer);
    const hashArray = Array.from(new Uint8Array(hashBuffer));
    return hashArray.map(b => b.toString(16).padStart(2, '0')).join('');
  }

  /**
   * Sanitize filename to prevent injection attacks
   */
  private static sanitizeFilename(filename: string): string | null {
    if (!filename) return null;

    // Remove path components
    const baseName = filename.split(/[/\\]/).pop() || '';

    // Remove null bytes
    let sanitized = baseName.replace(/\x00/g, '');

    // Remove special characters except alphanumeric, dash, underscore, dot, space
    sanitized = sanitized.replace(/[^a-zA-Z0-9\-_.\s]/g, '_');

    // Limit length
    if (sanitized.length > 255) {
      const ext = this.getFileExtension(sanitized);
      sanitized = sanitized.substring(0, 250) + ext;
    }

    // Must have valid content
    if (sanitized.length === 0 || sanitized === '.xml') {
      return null;
    }

    return sanitized;
  }

  // Helper methods
  private static getFileExtension(filename: string): string {
    const lastDot = filename.lastIndexOf('.');
    return lastDot >= 0 ? filename.substring(lastDot) : '';
  }

  private static async readFileHeader(file: File, size: number): Promise<number[]> {
    const slice = file.slice(0, size);
    const buffer = await slice.arrayBuffer();
    return Array.from(new Uint8Array(buffer));
  }

  private static async readFileChunk(
    file: File,
    start: number,
    size: number
  ): Promise<Uint8Array> {
    const slice = file.slice(start, start + size);
    const buffer = await slice.arrayBuffer();
    return new Uint8Array(buffer);
  }

  private static matchesMagicNumber(header: number[], magic: number[]): boolean {
    if (header.length < magic.length) return false;
    for (let i = 0; i < magic.length; i++) {
      if (header[i] !== magic[i]) return false;
    }
    return true;
  }

  private static formatBytes(bytes: number): string {
    if (bytes === 0) return '0 Bytes';
    const k = 1024;
    const sizes = ['Bytes', 'KB', 'MB', 'GB'];
    const i = Math.floor(Math.log(bytes) / Math.log(k));
    return parseFloat((bytes / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i];
  }

  private static extractHymnbookData(doc: Document): ParsedHymnbook {
    // Implementation specific to hymnbook XML structure
    // See ADR-SEC-001 for XML parsing details
    const root = doc.documentElement;

    return {
      id: crypto.randomUUID(),
      title: root.querySelector('meta > title')?.textContent || 'Unknown',
      year: parseInt(root.querySelector('meta > year')?.textContent || '0') || undefined,
      hymns: [] // Populate from document
    };
  }
}

interface ValidationResult {
  valid: boolean;
  error?: string;
}

interface ParsedHymnbook {
  id: string;
  title: string;
  year?: number;
  hymns: any[];
}
```

### 2. React Upload Component with Security

```typescript
// src/components/HymnbookUpload.tsx

import React, { useCallback, useState } from 'react';
import { SecureFileUploadService, UploadResult, UploadErrorCode } from '@/services/security/file-upload.service';

interface UploadState {
  status: 'idle' | 'validating' | 'processing' | 'success' | 'error';
  progress?: number;
  error?: string;
  errorCode?: UploadErrorCode;
}

export function HymnbookUpload({ onUploadComplete }: Props) {
  const [uploadState, setUploadState] = useState<UploadState>({ status: 'idle' });
  const [isDragging, setIsDragging] = useState(false);

  const handleFile = useCallback(async (file: File) => {
    setUploadState({ status: 'validating' });

    try {
      const result = await SecureFileUploadService.processUpload(file);

      if (result.success) {
        setUploadState({ status: 'success' });
        onUploadComplete?.(result.data!);
      } else {
        setUploadState({
          status: 'error',
          error: result.error,
          errorCode: result.errorCode
        });
      }
    } catch (error) {
      setUploadState({
        status: 'error',
        error: 'An unexpected error occurred'
      });
    }
  }, [onUploadComplete]);

  const handleDrop = useCallback((e: React.DragEvent) => {
    e.preventDefault();
    setIsDragging(false);

    const files = e.dataTransfer.files;
    if (files.length > 0) {
      handleFile(files[0]);
    }
  }, [handleFile]);

  const handleFileInput = useCallback((e: React.ChangeEvent<HTMLInputElement>) => {
    const files = e.target.files;
    if (files && files.length > 0) {
      handleFile(files[0]);
    }
    // Reset input to allow re-uploading same file
    e.target.value = '';
  }, [handleFile]);

  return (
    <div
      className={`upload-zone ${isDragging ? 'dragging' : ''} ${uploadState.status}`}
      onDragOver={(e) => { e.preventDefault(); setIsDragging(true); }}
      onDragLeave={() => setIsDragging(false)}
      onDrop={handleDrop}
    >
      <input
        type="file"
        accept=".xml,application/xml,text/xml"
        onChange={handleFileInput}
        disabled={uploadState.status === 'validating' || uploadState.status === 'processing'}
        aria-label="Upload hymnbook XML file"
      />

      {uploadState.status === 'validating' && (
        <div className="upload-status">
          Validating file...
        </div>
      )}

      {uploadState.status === 'error' && (
        <div className="upload-error" role="alert">
          <strong>Upload failed:</strong> {uploadState.error}
          {uploadState.errorCode === UploadErrorCode.FILE_TOO_LARGE && (
            <p>Maximum file size is 10MB.</p>
          )}
          {uploadState.errorCode === UploadErrorCode.INVALID_EXTENSION && (
            <p>Only .xml files are accepted.</p>
          )}
        </div>
      )}

      {uploadState.status === 'success' && (
        <div className="upload-success">
          Hymnbook uploaded successfully!
        </div>
      )}
    </div>
  );
}

interface Props {
  onUploadComplete?: (data: any) => void;
}
```

## Security Testing Requirements

### Unit Tests

```typescript
// src/services/security/__tests__/file-upload.test.ts

describe('SecureFileUploadService', () => {
  describe('File Metadata Validation', () => {
    it('should reject files exceeding size limit', async () => {
      const largeFile = new File(
        [new ArrayBuffer(15 * 1024 * 1024)],
        'large.xml',
        { type: 'application/xml' }
      );

      const result = await SecureFileUploadService.processUpload(largeFile);
      expect(result.success).toBe(false);
      expect(result.errorCode).toBe(UploadErrorCode.FILE_TOO_LARGE);
    });

    it('should reject non-XML extensions', async () => {
      const jsFile = new File(['content'], 'script.js', { type: 'application/javascript' });

      const result = await SecureFileUploadService.processUpload(jsFile);
      expect(result.success).toBe(false);
      expect(result.errorCode).toBe(UploadErrorCode.INVALID_EXTENSION);
    });

    it('should reject files with path traversal in name', async () => {
      const traversalFile = new File(
        ['<xml></xml>'],
        '../../../etc/passwd.xml',
        { type: 'application/xml' }
      );

      const result = await SecureFileUploadService.processUpload(traversalFile);
      // Should sanitize the filename, not reject (path traversal is sanitized)
      expect(result.success).toBe(true);
    });

    it('should reject empty files', async () => {
      const emptyFile = new File([], 'empty.xml', { type: 'application/xml' });

      const result = await SecureFileUploadService.processUpload(emptyFile);
      expect(result.success).toBe(false);
    });
  });

  describe('Content Type Detection', () => {
    it('should reject non-XML content with XML extension', async () => {
      // PNG file with XML extension
      const pngHeader = new Uint8Array([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      const fakeXmlFile = new File([pngHeader], 'image.xml', { type: 'application/xml' });

      const result = await SecureFileUploadService.processUpload(fakeXmlFile);
      expect(result.success).toBe(false);
      expect(result.errorCode).toBe(UploadErrorCode.INVALID_CONTENT_TYPE);
    });

    it('should accept valid XML with BOM', async () => {
      const xmlWithBOM = '\uFEFF<?xml version="1.0"?><hymnbook></hymnbook>';
      const file = new File([xmlWithBOM], 'valid.xml', { type: 'application/xml' });

      const result = await SecureFileUploadService.processUpload(file);
      expect(result.success).toBe(true);
    });

    it('should reject polyglot files', async () => {
      const polyglot = `<?xml version="1.0"?>
        <hymnbook>
          <script>alert('XSS')</script>
        </hymnbook>`;
      const file = new File([polyglot], 'polyglot.xml', { type: 'application/xml' });

      const result = await SecureFileUploadService.processUpload(file);
      expect(result.success).toBe(false);
    });
  });

  describe('Rate Limiting', () => {
    it('should enforce rate limits', async () => {
      const validXML = '<?xml version="1.0"?><hymnbook><meta><title>Test</title></meta><hymns></hymns></hymnbook>';

      // Upload 10 files rapidly
      for (let i = 0; i < 10; i++) {
        const file = new File([validXML], `test${i}.xml`, { type: 'application/xml' });
        await SecureFileUploadService.processUpload(file);
      }

      // 11th should be rate limited
      const file = new File([validXML], 'test11.xml', { type: 'application/xml' });
      const result = await SecureFileUploadService.processUpload(file);

      expect(result.success).toBe(false);
      expect(result.errorCode).toBe(UploadErrorCode.RATE_LIMITED);
    });
  });

  describe('Duplicate Detection', () => {
    it('should reject duplicate files', async () => {
      const validXML = '<?xml version="1.0"?><hymnbook><meta><title>Test</title></meta><hymns></hymns></hymnbook>';
      const file1 = new File([validXML], 'test1.xml', { type: 'application/xml' });
      const file2 = new File([validXML], 'test2.xml', { type: 'application/xml' });

      await SecureFileUploadService.processUpload(file1);
      const result = await SecureFileUploadService.processUpload(file2);

      expect(result.success).toBe(false);
      expect(result.errorCode).toBe(UploadErrorCode.DUPLICATE_FILE);
    });
  });
});
```

### Integration Tests

```typescript
// src/services/security/__tests__/file-upload.integration.test.ts

describe('File Upload Integration', () => {
  it('should process valid hymnbook files end-to-end', async () => {
    const validHymnbook = `<?xml version="1.0" encoding="UTF-8"?>
      <hymnbook id="test" version="1.0">
        <meta>
          <title>Test Gesangbuch</title>
          <year>2024</year>
        </meta>
        <hymns>
          <hymn id="h1" number="1">
            <name>Test Lied</name>
          </hymn>
        </hymns>
      </hymnbook>`;

    const file = new File([validHymnbook], 'gesangbuch.xml', {
      type: 'application/xml'
    });

    const result = await SecureFileUploadService.processUpload(file);

    expect(result.success).toBe(true);
    expect(result.data).toBeDefined();
    expect(result.data!.title).toBe('Test Gesangbuch');
    expect(result.data!.year).toBe(2024);
  });
});
```

## Consequences

### Positive
- Comprehensive protection against file-based attacks
- Multiple validation layers provide defense in depth
- Rate limiting prevents abuse
- Duplicate detection saves storage
- Clear error messages help users understand issues
- Streaming validation handles large files efficiently

### Negative
- Legitimate files with unusual characteristics may be rejected
- Rate limiting may frustrate power users
- Processing overhead for each upload

### Mitigation of Negatives
- Clear documentation of file requirements
- Configurable rate limits for different use cases
- Error messages guide users to correct issues

## References

- OWASP File Upload Cheat Sheet: https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html
- CWE-434: Unrestricted Upload of File with Dangerous Type: https://cwe.mitre.org/data/definitions/434.html
- Content-Type header security: https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Content-Type
