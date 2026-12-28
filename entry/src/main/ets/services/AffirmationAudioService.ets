import { fileIo } from '@kit.CoreFileKit';
import { audio } from '@kit.AudioKit';

export class AffirmationAudioService {
  private static async readAudio(path: string): Promise<Uint8Array> {
    const file: fileIo.File = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
    try {
      const stat: fileIo.Stat = await fileIo.stat(file.fd);
      if (stat.size <= 0) {
        return new Uint8Array(0);
      }
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const bytesRead: number = await fileIo.read(file.fd, buffer);
      return new Uint8Array(buffer, 0, bytesRead);
    } finally {
      await fileIo.close(file);
    }
  }

  static async play(path: string): Promise<void> {
    const source: Uint8Array = await AffirmationAudioService.readAudio(path);
    if (source.length === 0) {
      return;
    }
    let renderer: audio.AudioRenderer | undefined = undefined;
    let writeDataCallback: audio.AudioRendererWriteDataCallback | undefined = undefined;
    try {
      const options: audio.AudioRendererOptions = {
        streamInfo: {
          samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
          channels: audio.AudioChannel.CHANNEL_1,
          sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
          encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
        },
        rendererInfo: {
          usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
          rendererFlags: 0
        }
      };
      const activeRenderer: audio.AudioRenderer = await audio.createAudioRenderer(options);
      renderer = activeRenderer;
      let offset: number = 0;
      writeDataCallback = (data: ArrayBuffer): audio.AudioDataCallbackResult => {
        const output: Uint8Array = new Uint8Array(data);
        const remaining: number = Math.max(0, source.length - offset);
        const length: number = Math.min(output.length, remaining);
        if (length > 0) {
          output.set(source.subarray(offset, offset + length));
          offset += length;
        }
        if (length < output.length) {
          output.fill(0, length);
        }
        return audio.AudioDataCallbackResult.VALID;
      };
      activeRenderer.on('writeData', writeDataCallback);
      const reached: Promise<void> = new Promise<void>((resolve: () => void) => {
        activeRenderer.on('markReach', Math.max(1, Math.floor(source.length / 2)), () => { resolve(); });
      });
      await activeRenderer.start();
      await reached;
      await activeRenderer.stop();
    } finally {
      if (renderer !== undefined) {
        if (writeDataCallback !== undefined) {
          renderer.off('writeData', writeDataCallback);
        }
        await renderer.release();
      }
    }
  }
}
