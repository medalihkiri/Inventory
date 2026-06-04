/**
 * BarcodeScanner — ZXing wrapper for multi-format barcode detection.
 * Supports EAN-13, EAN-8, Code128, QR, UPC-A, UPC-E, ITF
 * (all formats common in Tunisian retail).
 */

const BARCODE_FORMATS = [
  ZXing.BarcodeFormat.EAN_13,
  ZXing.BarcodeFormat.EAN_8,
  ZXing.BarcodeFormat.CODE_128,
  ZXing.BarcodeFormat.QR_CODE,
  ZXing.BarcodeFormat.UPC_A,
  ZXing.BarcodeFormat.UPC_E,
  ZXing.BarcodeFormat.ITF,
];

export class BarcodeScanner {
  #videoEl;
  #canvasEl;
  #onScan;
  #reader;
  #stream     = null;
  #running    = false;
  #facingMode = 'environment'; // rear camera by default
  #rafId      = null;

  constructor({ videoEl, canvasEl, onScan }) {
    this.#videoEl  = videoEl;
    this.#canvasEl = canvasEl;
    this.#onScan   = onScan;

    const hints = new Map();
    hints.set(ZXing.DecodeHintType.POSSIBLE_FORMATS, BARCODE_FORMATS);
    hints.set(ZXing.DecodeHintType.TRY_HARDER, true);

    this.#reader = new ZXing.MultiFormatReader();
    this.#reader.setHints(hints);
  }

  async start() {
    await this.#openCamera();
    this.#running = true;
    this.#loop();
  }

  stop() {
    this.#running = false;
    cancelAnimationFrame(this.#rafId);
    this.#stream?.getTracks().forEach(t => t.stop());
    this.#stream = null;
  }

  async flipCamera() {
    this.stop();
    this.#facingMode = this.#facingMode === 'environment' ? 'user' : 'environment';
    await this.start();
  }

  async #openCamera() {
    if (this.#stream) {
      this.#stream.getTracks().forEach(t => t.stop());
    }

    const constraints = {
      video: {
        facingMode: { ideal: this.#facingMode },
        width:      { ideal: 1920 },
        height:     { ideal: 1080 },
      },
      audio: false,
    };

    try {
      this.#stream = await navigator.mediaDevices.getUserMedia(constraints);
    } catch {
      // Fallback: any camera
      this.#stream = await navigator.mediaDevices.getUserMedia({ video: true, audio: false });
    }

    this.#videoEl.srcObject = this.#stream;
    await new Promise(resolve => {
      this.#videoEl.onloadedmetadata = () => {
        this.#videoEl.play();
        resolve();
      };
    });

    // Resize canvas to match video
    this.#canvasEl.width  = this.#videoEl.videoWidth;
    this.#canvasEl.height = this.#videoEl.videoHeight;
  }

  #loop() {
    if (!this.#running) return;

    // Decode every ~100ms (10fps decode rate — saves battery)
    this.#rafId = requestAnimationFrame(() => {
      setTimeout(() => {
        this.#decode();
        this.#loop();
      }, 100);
    });
  }

  #decode() {
    if (this.#videoEl.readyState < HTMLMediaElement.HAVE_ENOUGH_DATA) return;

    const ctx = this.#canvasEl.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(this.#videoEl, 0, 0, this.#canvasEl.width, this.#canvasEl.height);

    const imageData = ctx.getImageData(0, 0, this.#canvasEl.width, this.#canvasEl.height);
    const lum       = new ZXing.RGBLuminanceSource(imageData.data, this.#canvasEl.width, this.#canvasEl.height);
    const bitmap    = new ZXing.BinaryBitmap(new ZXing.HybridBinarizer(lum));

    try {
      const result = this.#reader.decode(bitmap);
      if (result?.getText()) {
        this.#onScan(result.getText());
      }
    } catch (e) {
      // NotFoundException means no barcode in frame — normal, ignore
      if (!(e instanceof ZXing.NotFoundException)) {
        console.warn('[Scanner]', e);
      }
    }
  }
}
