import { Injectable, Logger } from '@nestjs/common';
import { execFile } from 'child_process';
import { unlinkSync } from 'fs';
import { tmpdir } from 'os';
import { join } from 'path';

/**
 * OCR via tesseract.js (local, no paid API). Members upload PDFs, so we render
 * page 1 to PNG with poppler's `pdftoppm`, run tesseract (eng+mar by default),
 * then parse a few Index-II fields. Degrades gracefully if anything is missing.
 *
 * Env: OCR_ENABLED (default true) · OCR_LANGS (default "eng+mar") · OCR_DPI (200)
 * First run downloads the tesseract language data (needs internet, or set a
 * local langPath). In Docker, poppler-utils is installed for pdftoppm.
 */
@Injectable()
export class OcrService {
  private log = new Logger('OCR');

  private enabled() {
    return (process.env.OCR_ENABLED ?? 'true') !== 'false';
  }

  async extractFromFile(absPath: string) {
    if (!this.enabled()) return { enabled: false, fields: {}, note: 'OCR disabled' };
    let imagePath = absPath;
    let cleanup = false;
    try {
      if (/\.pdf$/i.test(absPath)) {
        imagePath = await this.pdfToPng(absPath);
        cleanup = true;
      }
      const langs = process.env.OCR_LANGS || 'eng+mar';
      const { createWorker } = await import('tesseract.js');
      const worker = await createWorker(langs);
      const { data } = await worker.recognize(imagePath);
      await worker.terminate();
      return { enabled: true, fields: this.parseIndexII(data.text || ''), textLength: (data.text || '').length };
    } catch (e: any) {
      this.log.warn(`OCR failed: ${e?.message}`);
      return { enabled: true, fields: {}, error: e?.message, note: 'OCR failed — confirm details manually' };
    } finally {
      if (cleanup) { try { unlinkSync(imagePath); } catch { /* ignore */ } }
    }
  }

  private pdfToPng(pdfPath: string): Promise<string> {
    const dpi = process.env.OCR_DPI || '200';
    const prefix = join(tmpdir(), `ocr_${Date.now()}`);
    return new Promise((resolve, reject) => {
      execFile('pdftoppm', ['-png', '-r', dpi, '-f', '1', '-l', '1', '-singlefile', pdfPath, prefix], (err) => {
        if (err) return reject(new Error('pdftoppm not available or failed (install poppler-utils)'));
        resolve(`${prefix}.png`);
      });
    });
  }

  /** Best-effort field extraction from Index-II text. Owner reviews/confirms. */
  private parseIndexII(text: string) {
    const dates = text.match(/\b\d{1,2}[\/-]\d{1,2}[\/-]\d{2,4}\b/g) || [];
    const amount = text.match(/(?:₹|rs\.?|inr)\s*[\d,]{4,}/i);
    const docRef = text.match(/\b\d{3,6}\s*\/\s*\d{4}\b/);
    const area = text.match(/[\d.]+\s*(?:sq\.?\s*(?:ft|mtr|m)|चौ)/i);
    return {
      documentDate: dates[0] ?? null,
      consideration: amount ? amount[0].replace(/\s+/g, ' ') : null,
      documentRef: docRef ? docRef[0].replace(/\s+/g, '') : null,
      area: area ? area[0] : null,
      textSnippet: text.trim().slice(0, 500),
    };
  }
}
