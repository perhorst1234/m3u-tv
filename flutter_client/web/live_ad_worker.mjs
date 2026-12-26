import { loadPyodide } from './js/live-ad/pyodide.mjs';

async function asset(path) {
  const response = await fetch(new URL(path, import.meta.url));
  if (!response.ok) throw new Error(`Could not load live ad asset (${response.status})`);
  return response;
}

self.onmessage = async ({ data: { profile } }) => {
  try {
    const [python, source, template, script] = await Promise.all([
      loadPyodide({ indexURL: new URL('./js/live-ad/', import.meta.url).href }),
      asset('./js/live-ad/adhush.zip').then(response => response.arrayBuffer()),
      asset(`./${profile.template}`).then(response => response.arrayBuffer()),
      asset('./live_ad_detector.py?v=2').then(response => response.text()),
    ]);
    await python.loadPackage('numpy');
    python.unpackArchive(source, 'zip');
    python.FS.writeFile('logo.npz', new Uint8Array(template));
    python.globals.set('profile_width', profile.width);
    python.globals.set('profile_height', profile.height);
    python.globals.set('profile_threshold', profile.threshold);
    python.runPython(script);
    const detect = python.globals.get('detect');
    const reset = python.globals.get('reset');
    let generation = -1;

    self.onmessage = ({ data }) => {
      try {
        if (data.generation !== generation) {
          generation = data.generation;
          reset();
        }
        const mute = detect(new Uint8Array(data.pixels), data.mediaTime);
        self.postMessage({ generation, mute });
      } catch (error) {
        console.warn('Live ad detection failed', error.message);
        self.postMessage({ error: true });
      }
    };
    self.postMessage({ ready: true });
  } catch (error) {
    console.warn('Live ad detection could not start', error.message);
    self.postMessage({ error: true });
  }
};
