"use strict";
// Voz de rádio no navegador (Web Audio), para ouvir as falas como o jogo vai tocá-las. As
// características são as da ficha (voice.radio → "radio" no engineer.json), as mesmas de
// RADIO_DEFAULT em scripts/race/race_engineer.gd, com as mesmas contas:
//   low_cut / high_cut   passa-altas e passa-baixas sem ressonância (Q 0,5)
//   body / mids / presence   ganho em 320 Hz, 1 kHz e 3,2 kHz (as bandas do equalizador do jogo;
//                        aqui, três filtros de pico de largura parecida); as bandas de 100 Hz e
//                        10 kHz do jogo acompanham os cortes (aqui, duas prateleiras)
//   drive      a curva de overdrive do Godot com ganho de entrada de 0 a +12 dB (saída −10 dB)
//   crush      quantização de 12 a 5 bits
//   compress   limiar de −6 a −32 dB, razão de 2 a 10:1, ganho de 0 a +7 dB depois
//   hiss / crackle   ruído branco pelos mesmos filtros, de −52 a −20 dB, e estalos ao acaso
//   click / beep     clique do botão (−24 a −4 dB) e bipe de 1050 Hz no fim (−26 a −8 dB); 0 = sem
//   gain       volume final
// O preview é uma aproximação: o equalizador e o compressor do navegador não são os do Godot.
const Radio = (() => {
  let ctx = null;
  let current = null;
  const cache = new Map();
  const lerp = (a, b, t) => a + (b - a) * t;
  const clamp = (v, a, b) => Math.min(Math.max(v, a), b);
  const db = (v) => Math.pow(10, v / 20);
  const DEFAULT = {
    low_cut: 300, high_cut: 3600, body: 1, mids: 4, presence: -2, drive: 0.3, crush: 0, compress: 0.6,
    hiss: 0.35, crackle: 0.15, click: 0.6, beep: 0.5, gain: 0,
  };

  function context() {
    if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
    if (ctx.state === "suspended") ctx.resume();
    return ctx;
  }

  async function load(url) {
    if (cache.has(url)) return cache.get(url);
    const res = await fetch(url);
    if (!res.ok) throw new Error(`Não consegui carregar o áudio (${res.status}).`);
    const audio = await context().decodeAudioData(await res.arrayBuffer());
    cache.set(url, audio);
    if (cache.size > 60) cache.delete(cache.keys().next().value);
    return audio;
  }

  /** As características completas (o que falta fica no padrão) e os números derivados delas. */
  function params(src) {
    const p = { ...DEFAULT };
    for (const key of Object.keys(DEFAULT)) {
      const v = src ? Number(src[key]) : NaN;
      if (Number.isFinite(v)) p[key] = v;
    }
    const threshold = p.compress > 0.01 ? lerp(-6, -32, p.compress) : 0;
    const ratio = p.compress > 0.01 ? lerp(2, 10, p.compress) : 1;
    // o compressor do navegador já repõe parte do volume sozinho (0,6 × o que tira em 0 dB):
    // o ganho daqui é o do jogo menos isso, para o volume ficar parecido
    const auto = -0.6 * threshold * (1 - 1 / ratio);
    return {
      ...p, threshold, ratio,
      makeupDb: (p.compress > 0.01 ? lerp(0, 7, p.compress) : 0) - auto,
      lowShelfDb: -12 * clamp((p.low_cut - 120) / 380, 0, 1),
      highShelfDb: -20 * clamp((8000 - p.high_cut) / 4000, 0, 1),
      preDb: 12 * p.drive, postDb: -10 * p.drive,
      bits: lerp(12, 5, p.crush),
      hissDb: lerp(-52, -20, p.hiss), clickDb: lerp(-24, -4, p.click), beepDb: lerp(-26, -8, p.beep),
    };
  }

  function noise(c, seconds) {
    const buf = c.createBuffer(1, Math.max(1, Math.round(c.sampleRate * seconds)), c.sampleRate);
    const d = buf.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    return buf;
  }

  /** Os sete filtros da banda e do timbre, em série. Devolve {input, output, set(p)}. */
  function band(c, p) {
    const make = (type, freq, q) => {
      const f = c.createBiquadFilter();
      f.type = type; f.frequency.value = freq;
      if (q !== undefined) f.Q.value = q;
      return f;
    };
    // (no passa-altas/baixas do navegador o Q é em dB: −6 dB = Q 0,5, sem pico no corte)
    const hp = make("highpass", p.low_cut, -6.02);
    const lp = make("lowpass", p.high_cut, -6.02);
    const ls = make("lowshelf", 180);
    const body = make("peaking", 320, 0.8);
    const mids = make("peaking", 1000, 0.8);
    const pres = make("peaking", 3200, 0.8);
    const hs = make("highshelf", 5600);
    const chain = [hp, lp, ls, body, mids, pres, hs];
    for (let i = 0; i < chain.length - 1; i++) chain[i].connect(chain[i + 1]);
    const set = (q) => {
      hp.frequency.value = q.low_cut; lp.frequency.value = q.high_cut;
      ls.gain.value = q.lowShelfDb; body.gain.value = q.body; mids.gain.value = q.mids; pres.gain.value = q.presence;
      hs.gain.value = q.highShelfDb;
    };
    set(p);
    return { input: hp, output: hs, set, chain };
  }

  /** A curva de overdrive do Godot (AudioEffectDistortion, MODE_OVERDRIVE), com o ganho de entrada. */
  function driveCurve(preDb) {
    const n = 4096, out = new Float32Array(n), pre = db(preDb);
    for (let i = 0; i < n; i++) {
      const x = (i / (n - 1) * 2 - 1) * pre * 0.686306;
      const z = 1 + Math.exp(Math.sqrt(Math.abs(x)) * -0.75);
      out[i] = (Math.exp(x) - Math.exp(-x * z)) / (Math.exp(x) + Math.exp(-x));
    }
    return out;
  }

  /** Quantização em `bits` (o MODE_LOFI do Godot): uma escada. */
  function crushCurve(bits) {
    const n = 16384, out = new Float32Array(n), mult = Math.pow(2, bits);
    for (let i = 0; i < n; i++) out[i] = Math.round((i / (n - 1) * 2 - 1) * mult) / mult;
    return out;
  }

  function linearCurve() { return new Float32Array([-1, 1]); }

  /** Um estouro curto de ruído com decaimento (o clique do botão do rádio, ou um estalo). */
  function burst(c, dest, at, seconds, gain, sources) {
    const src = c.createBufferSource();
    src.buffer = noise(c, seconds);
    const bp = c.createBiquadFilter();
    bp.type = "bandpass"; bp.frequency.value = 1800; bp.Q.value = 0.8;
    const g = c.createGain();
    g.gain.setValueAtTime(Math.max(gain, 0.0006), at);
    g.gain.exponentialRampToValueAtTime(0.0005, at + seconds);
    src.connect(bp); bp.connect(g); g.connect(dest);
    src.start(at); src.stop(at + seconds + 0.01);
    sources.push(src);
  }

  function stop(natural = false) {
    if (!current) return;
    clearTimeout(current.timer);
    for (const s of current.sources) { try { s.stop(); } catch { /* já parou */ } }
    try { current.out.disconnect(); } catch { /* já desligado */ }
    const done = current.onend;
    current = null;
    if (done) done(natural);
  }

  /** Aplica as características no que está tocando (o que é agendado — clique, bipe, estalos —
   *  só muda na próxima vez). */
  function update(src) {
    if (!current || !current.live) return;
    const p = params(src), n = current.live;
    n.voiceBand.set(p); n.hissBand.set(p);
    n.shaper.curve = p.drive > 0.01 ? driveCurve(p.preDb) : linearCurve();
    n.post.gain.value = p.drive > 0.01 ? db(p.postDb) : 1;
    n.crusher.curve = p.crush > 0.01 ? crushCurve(p.bits) : linearCurve();
    n.comp.threshold.value = p.threshold; n.comp.ratio.value = p.ratio;
    n.makeup.gain.value = db(p.makeupDb);
    n.hissLevel.gain.value = p.hiss > 0.01 ? 0.35 * db(p.hissDb) : 0;
    n.master.gain.value = db(p.gain);
  }

  /** Toca `url`. opções: radio (liga a voz de rádio), params (as características), onend(natural)
   *  quando acabar (natural = true) ou for parado (false). */
  async function play(url, opts = {}) {
    stop();
    const c = context();
    const buf = await load(url);
    const out = c.createGain();
    out.connect(c.destination);
    const sources = [];
    const t0 = c.currentTime + 0.04;
    const voice = c.createBufferSource();
    voice.buffer = buf;
    sources.push(voice);
    let end, live = null;
    if (!opts.radio) {
      voice.connect(out);
      voice.start(t0);
      end = t0 + buf.duration;
    } else {
      const p = params(opts.params);
      const hasClick = p.click > 0.01, hasBeep = p.beep > 0.01;
      const start = t0 + (hasClick ? 0.12 : 0.02);       // depois do clique de abrir
      const master = c.createGain(); master.gain.value = db(p.gain);
      master.connect(out);
      const voiceBand = band(c, p);
      const shaper = c.createWaveShaper(); shaper.oversample = "2x";
      const post = c.createGain();
      const crusher = c.createWaveShaper();
      const comp = c.createDynamicsCompressor();
      comp.knee.value = 0; comp.attack.value = 0.001; comp.release.value = 0.12;
      const makeup = c.createGain();
      // um limitador simples no fim, como o do canal do jogo
      const limit = c.createDynamicsCompressor();
      limit.threshold.value = -1.5; limit.ratio.value = 20; limit.knee.value = 0; limit.attack.value = 0.001; limit.release.value = 0.05;
      voice.connect(voiceBand.input); voiceBand.output.connect(shaper); shaper.connect(post); post.connect(crusher);
      crusher.connect(comp); comp.connect(makeup); makeup.connect(limit); limit.connect(master);
      voice.start(start);
      end = start + buf.duration;
      // chiado de fundo, pelos mesmos filtros, enquanto o canal está aberto
      const hiss = c.createBufferSource();
      hiss.buffer = noise(c, 2); hiss.loop = true;
      const hissBand = band(c, p);
      const hissLevel = c.createGain();
      const hissGate = c.createGain();
      hissGate.gain.setValueAtTime(0, t0);
      hissGate.gain.linearRampToValueAtTime(1, t0 + 0.05);
      hissGate.gain.setValueAtTime(1, end + 0.05);
      hissGate.gain.linearRampToValueAtTime(0, end + 0.12);
      hiss.connect(hissBand.input); hissBand.output.connect(hissLevel); hissLevel.connect(hissGate); hissGate.connect(comp);
      hiss.start(t0); hiss.stop(end + 0.2);
      sources.push(hiss);
      live = { voiceBand, hissBand, shaper, post, crusher, comp, makeup, hissLevel, master };
      current = { live };                               // (só para o update preencher os valores)
      update(opts.params);
      current = null;
      if (p.crackle > 0.01 && p.hiss > 0.01) {         // estalos ocasionais
        const gap = lerp(1.6, 0.25, p.crackle);
        for (let t = start + 0.15 + Math.random() * gap; t < end; t += gap * (0.5 + Math.random())) {
          burst(c, master, t, 0.006 + Math.random() * 0.012, db(p.hissDb + 8) * (0.5 + Math.random()), sources);
        }
      }
      if (hasClick) burst(c, master, t0, 0.09, 0.85 * db(p.clickDb), sources);      // clique ao abrir
      let close = end + 0.03;
      if (hasBeep) {                                    // bipe de fim de transmissão
        const level = 0.8 * db(p.beepDb);
        const osc = c.createOscillator();
        osc.type = "sine"; osc.frequency.value = 1050;
        const og = c.createGain();
        og.gain.setValueAtTime(0, end + 0.02);
        og.gain.linearRampToValueAtTime(level, end + 0.025);
        og.gain.setValueAtTime(level, end + 0.085);
        og.gain.linearRampToValueAtTime(0, end + 0.09);
        osc.connect(og); og.connect(master);
        osc.start(end + 0.02); osc.stop(end + 0.1);
        sources.push(osc);
        close = end + 0.11;
      }
      if (hasClick) burst(c, master, close, 0.09, 0.85 * db(p.clickDb), sources);   // clique ao fechar
      end = close + 0.09;
    }
    const me = { sources, out, live, onend: opts.onend || null, timer: 0 };
    me.timer = setTimeout(() => { if (current === me) stop(true); }, (end - c.currentTime) * 1000 + 60);
    current = me;
  }

  /** A resposta em frequência (dB) da banda e do timbre nas frequências `freqs` (Float32Array). */
  let probe = null;
  function response(src, freqs) {
    if (!probe) probe = new (window.OfflineAudioContext || window.webkitOfflineAudioContext)(1, 1, 44100);
    const b = band(probe, params(src));
    const total = new Float32Array(freqs.length), mag = new Float32Array(freqs.length), phase = new Float32Array(freqs.length);
    for (const f of b.chain) {
      f.getFrequencyResponse(freqs, mag, phase);
      for (let i = 0; i < total.length; i++) total[i] += 20 * Math.log10(Math.max(mag[i], 1e-6));
    }
    return total;
  }

  return { play, stop: () => stop(false), update, params, response, DEFAULT, playing: () => !!current };
})();
