const sampleIntervalMs = 1000 / 15;
const staleFrameMs = 1500;
const defaultProfile = {
  template: 'ziggo_sport_logo.npz', x: 267, y: 6, width: 46, height: 15, threshold: 0.4,
};

export function attach(video, profile = defaultProfile) {
  const canvas = document.createElement('canvas');
  canvas.width = profile.width;
  canvas.height = profile.height;
  const context = canvas.getContext('2d', { willReadFrequently: true });
  if (!context) return { dispose() {} };

  // The editor sets its cross-origin policy on HTML responses. A blob
  // worker inherits the page's policy and imports the same-origin module.
  const entry = new URL('./live_ad_worker.mjs?v=2', import.meta.url).href;
  const bootstrap = URL.createObjectURL(new Blob([
    `import ${JSON.stringify(entry)};`,
  ], { type: 'text/javascript' }));
  const worker = new Worker(bootstrap, { type: 'module' });
  const listeners = new AbortController();
  let ready = false;
  let disposed = false;
  let generation = 0;
  let pendingSince = null;
  let lastMediaTime = null;
  let lastFrameAt = 0;
  let mutedBeforeAd = null;

  function applyMute(mute) {
    if (mute && mutedBeforeAd === null) {
      mutedBeforeAd = video.muted;
      video.muted = true;
    } else if (!mute && mutedBeforeAd !== null) {
      video.muted = mutedBeforeAd;
      mutedBeforeAd = null;
    }
  }

  function reset() {
    generation++;
    pendingSince = null;
    lastMediaTime = null;
    applyMute(false);
  }

  function dispose() {
    if (disposed) return;
    disposed = true;
    clearInterval(timer);
    listeners.abort();
    worker.terminate();
    URL.revokeObjectURL(bootstrap);
    reset();
  }

  function sample() {
    if (!ready || video.paused || video.seeking || video.readyState < 2 ||
        document.hidden || !video.videoWidth || !video.videoHeight) {
      if (lastMediaTime !== null) reset();
      return;
    }

    const now = performance.now();
    if (pendingSince !== null) {
      if (now - pendingSince > staleFrameMs) dispose();
      return;
    }

    const mediaTime = video.currentTime;
    if (mediaTime === lastMediaTime) {
      if (now - lastFrameAt > staleFrameMs) reset();
      return;
    }
    if (lastMediaTime !== null &&
        (mediaTime < lastMediaTime || now - lastFrameAt > staleFrameMs)) {
      reset();
    }

    // Sample the frame already being played. The worker receives only this
    // small crop and never makes a request to the streaming provider.
    try {
      context.drawImage(video,
        profile.x * video.videoWidth / 320, profile.y * video.videoHeight / 180,
        profile.width * video.videoWidth / 320, profile.height * video.videoHeight / 180,
        0, 0, canvas.width, canvas.height);
      const { data } = context.getImageData(0, 0, canvas.width, canvas.height);
      pendingSince = lastFrameAt = now;
      lastMediaTime = mediaTime;
      worker.postMessage({ generation, mediaTime, pixels: data.buffer }, [data.buffer]);
    } catch (error) {
      // Protected or cross-origin media can refuse canvas sampling.
      console.warn('Live ad muting could not read the video frame', error.name);
      dispose();
    }
  }

  worker.onmessage = ({ data }) => {
    if (disposed) return;
    if (data.ready) {
      URL.revokeObjectURL(bootstrap);
      ready = true;
    } else if (data.error) {
      dispose();
    } else if (data.generation === generation) {
      pendingSince = null;
      applyMute(data.mute);
    }
  };
  worker.onerror = dispose;
  worker.postMessage({ profile });
  for (const event of ['pause', 'seeking', 'emptied', 'ended', 'error']) {
    video.addEventListener(event, reset, { signal: listeners.signal });
  }
  document.addEventListener('visibilitychange', reset, { signal: listeners.signal });
  const timer = setInterval(sample, sampleIntervalMs);
  return { dispose };
}

globalThis.M3uLiveAdMute = { attach };
