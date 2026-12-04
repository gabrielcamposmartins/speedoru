"use strict";
// Estúdio de engenheiros do Speedoru — a página. Sem bibliotecas: funciona offline.
// O servidor (tools/engineer_studio.py) faz todo o trabalho; aqui só se mostra o estado e se pede.

const $ = (sel, el = document) => el.querySelector(sel);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const S = {
  state: null,            // /api/state: serviços, engenheiros, fila
  sel: localStorage.getItem("speedoru-studio-eng") || null,
  detail: null,           // /api/engineers/<id>
  tab: "ficha",
  cat: "instrucao",
  sig: "",                // assinatura das tarefas do engenheiro aberto (mudou → recarrega o detalhe)
  pending: false,         // há um redesenho esperando o usuário sair de um campo
  // voz de rádio no preview: ligada por padrão, com as características da ficha (aba Rádio)
  radio: { on: localStorage.getItem("speedoru-studio-radio") !== "0", loop: false, line: null, lang: null, saving: 0 },
};
const STATUS_AUDIO = {
  ok: ["ok", "ok"], antigo: ["antigo", "meio"], falta: ["sem áudio", "meio"], problema: ["com problema", "mal"],
  sem_texto: ["sem versão falada", "mal"],
};

// ───────────────────────────────────────────── servidor

async function api(method, path, body) {
  const res = await fetch(path, { method, headers: { "Content-Type": "application/json" }, body: method === "GET" ? undefined : JSON.stringify(body || {}) });
  let data = null;
  try { data = await res.json(); } catch { /* resposta sem JSON */ }
  if (!res.ok) {
    const err = new Error((data && data.erro) || `Erro ${res.status}`);
    err.status = res.status;
    err.data = data || {};
    throw err;
  }
  return data;
}

let avisoTimer = 0;
function aviso(texto, bom = false) {
  const el = $("#aviso");
  el.textContent = texto;
  el.className = "aviso" + (bom ? " bom" : "");
  el.hidden = false;
  clearTimeout(avisoTimer);
  avisoTimer = setTimeout(() => { el.hidden = true; }, bom ? 2500 : 9000);
}

/** Diálogo de confirmação. `corpo` é HTML já escapado. Devolve os campos do formulário, ou null. */
function perguntar(titulo, corpo, rotulo = "Confirmar") {
  const dlg = $("#dialogo");
  $("#dialogo-titulo").textContent = titulo;
  $("#dialogo-corpo").innerHTML = corpo;
  $("#dialogo-sim").textContent = rotulo;
  dlg.returnValue = "nao";
  dlg.showModal();
  return new Promise((resolve) => {
    dlg.addEventListener("close", () => {
      if (dlg.returnValue !== "sim") return resolve(null);
      const out = {};
      for (const el of dlg.querySelectorAll("[name]")) out[el.name] = el.value;
      resolve(out);
    }, { once: true });
  });
}

/** Pede uma tarefa. Com `custo`, mostra antes quantas imagens ou áudios serão gerados e só
 *  manda depois do clique; o servidor confere a quantidade e recusa se ela tiver mudado. */
async function tarefa(body, custo) {
  const id = S.sel;
  let quantidade = custo ? custo.quantidade : undefined;
  for (let volta = 0; volta < 2; volta++) {
    if (custo) {
      const ok = await perguntar(custo.titulo, `<div class="custo-claro">${esc(custo.texto(quantidade))}</div><p class="nota">${esc(custo.nota || "")}</p>${custo.extra || ""}`, custo.rotulo || "Gerar");
      if (!ok) return;
      if (custo.coletar) {              // campos do diálogo (ex.: o seed) que vão junto no pedido
        const extra = custo.coletar(ok);
        if (extra === null) return;
        Object.assign(body, extra);
      }
    }
    try {
      await api("POST", `/api/engineers/${id}/jobs`, { ...body, confirmar: quantidade });
      await atualizar();
      return;
    } catch (err) {
      if (err.status === 409 && custo && err.data.quantidade !== undefined && err.data.quantidade !== quantidade) {
        quantidade = err.data.quantidade;     // a conta mudou: mostra de novo, com o número certo
        continue;
      }
      aviso(err.message);
      return;
    }
  }
}

// ───────────────────────────────────────────── estado e redesenho

async function atualizar() {
  try {
    S.state = await api("GET", "/api/state");
  } catch (err) {
    $("#servicos").innerHTML = `<span class="chip mal">o servidor do estúdio não respondeu</span>`;
    return;
  }
  const ids = S.state.engineers.map((e) => e.id);
  if (!S.sel || !ids.includes(S.sel)) S.sel = ids[0] || null;
  desenharServicos();
  desenharLista();
  desenharFila();
  const sig = S.sel + "|" + S.state.jobs.filter((j) => j.engineer === S.sel).map((j) => `${j.id}:${j.status}:${j.done}`).join(",");
  if (sig !== S.sig || !S.detail || S.detail.id !== S.sel) {
    S.sig = sig;
    await carregarDetalhe();
  }
}

async function carregarDetalhe() {
  if (!S.sel) {
    S.detail = null;
    $("#detalhe").innerHTML = `<p class="vazio">Nenhum engenheiro ainda. Crie o primeiro com “Novo engenheiro”.</p>`;
    return;
  }
  try {
    const antes = S.detail;
    S.detail = await api("GET", `/api/engineers/${S.sel}`);
    // (um controle da aba Rádio ainda sendo arrastado ou gravado: vale o que está na tela)
    if (antes && antes.id === S.detail.id && (S.radio.saving || (document.activeElement && document.activeElement.classList.contains("radio-par")))) S.detail.radio = antes.radio;
  } catch (err) {
    S.detail = null;
    $("#detalhe").innerHTML = `<div class="erro">${esc(err.message)}</div>`;
    return;
  }
  desenharDetalhe();
}

function desenharServicos() {
  const s = S.state.services;
  const chaves = Object.entries(s.image.keys).filter(([, origem]) => origem);
  const partes = [
    chipVoz(s.voice),
    s.claude.found ? `<span class="chip ok">texto: Claude Code</span>` : `<span class="chip mal">texto: Claude Code não encontrado</span>`,
    chaves.length
      ? `<span class="chip ok" title="${esc(chaves.map(([p, o]) => `${p}: ${o}`).join(" · "))}">imagem: ${esc(s.image.provider)} (chave em ${esc(s.image.keys[s.image.provider] || "")})</span>`
      : `<span class="chip mal">imagem: nenhuma chave encontrada</span>`,
  ];
  $("#servicos").innerHTML = partes.join("");
}

function desenharLista() {
  const cards = S.state.engineers.map((e) => {
    const audio = Object.entries(e.audio || {}).map(([lang, c]) => `${lang} ${c.ok}/${e.lines}`).join(" · ");
    const falta = e.error ? `<div class="falta">ficha com erro: ${esc(e.error)}</div>`
      : e.missing.length ? `<div class="falta">falta: ${esc(e.missing.join(", "))}</div>` : `<div class="pronto">completo</div>`;
    return `<button class="eng ${e.id === S.sel ? "ativo" : ""}" data-act="abrir" data-id="${esc(e.id)}">
      <span class="foto" style="${e.portrait ? `background-image:url('${esc(e.portrait)}')` : ""}"></span>
      <span><span class="nome">${esc(e.name)}</span>
        <div class="linha">${esc(e.role || e.id)}</div>
        <div class="linha">${e.portraits}/${e.portraits_total} retratos · ${e.lines} falas</div>
        <div class="linha">áudios: ${esc(audio || "–")}</div>${falta}</span>
    </button>`;
  });
  $("#lista").innerHTML = cards.join("") + `<button class="botao largo" data-act="novo">+ Novo engenheiro</button>`;
}

function desenharFila() {
  const jobs = [...S.state.jobs].reverse();
  const nomes = { fila: "na fila", rodando: "rodando", feito: "pronto", erro: "erro", cancelado: "cancelado" };
  const html = jobs.map((j) => {
    const pct = j.total ? Math.round(100 * j.done / j.total) : (j.status === "feito" ? 100 : 0);
    const podeCancelar = j.status === "fila" || (j.status === "rodando" && !j.cancelling);
    return `<div class="tarefa ${j.status}">
      <div class="rot">${esc(j.label)}</div>
      <div class="custo">${esc(nomes[j.status])}${j.cancelling && j.status === "rodando" ? " · parando depois do item atual" : ""} · fila ${esc(j.queue)} · ${esc(j.cost)}${j.total ? ` · ${j.done}/${j.total}` : ""}</div>
      ${j.status === "rodando" || j.status === "fila" ? `<div class="barra"><i style="width:${pct}%"></i></div>` : ""}
      ${j.error ? `<div class="msg-erro">${esc(j.error)}</div>` : ""}
      ${j.log.length ? `<pre>${esc(j.log.slice(-6).join("\n"))}</pre>` : ""}
      ${podeCancelar ? `<button class="botao mini" data-act="cancelar" data-id="${esc(j.id)}">Cancelar</button>` : ""}
    </div>`;
  });
  $("#fila").innerHTML = `<h3>Fila de tarefas</h3>` + (html.join("") || `<p class="nota">Nada rodando. As tarefas rodam no servidor: fechar a página não interrompe.</p>`);
}

function digitando() {
  const el = document.activeElement;
  return el && $("#detalhe").contains(el) && ["INPUT", "TEXTAREA", "SELECT"].includes(el.tagName);
}

function desenharDetalhe(forcar = false) {
  if (!forcar && digitando()) { S.pending = true; return; }    // não tira o campo de baixo de quem digita
  S.pending = false;
  const d = S.detail;
  if (!d) return;
  const rolagem = $("#detalhe").scrollTop;
  const cortados = d.portraits.filter((x) => x.cut.length && x.exists).length;
  const semRetrato = d.portraits.filter((x) => !x.exists || x.stale).length;
  const semAudio = Object.values(d.voice).reduce((n, v) => n + v.counts.falta + v.counts.antigo + v.counts.problema, 0);
  const abas = [
    ["ficha", "Ficha", ""], ["retratos", "Retratos", cortados + semRetrato || ""], ["voz", "Voz", semAudio || ""],
    ["falas", "Falas", d.lines.length], ["radio", "Rádio", ""], ["exportar", "Exportar", ""],
  ];
  const corpo = { ficha: abaFicha, retratos: abaRetratos, voz: abaVoz, falas: abaFalas, radio: abaRadio, exportar: abaExportar }[S.tab](d);
  $("#detalhe").innerHTML = `
    <div class="cabeca"><h2>${esc(d.sheet.name || d.id)}</h2><span class="fino">${esc(d.sheet.role || "")} · ${esc(d.sheet.team || "")} · id ${esc(d.id)}</span></div>
    ${painelRadio(d)}
    ${d.sheet_busy ? `<div class="alerta">Uma tarefa está reescrevendo a ficha: a edição volta quando ela terminar.</div>` : ""}
    <nav class="abas">${abas.map(([id, nome, n]) => `<button data-act="aba" data-id="${id}" class="${S.tab === id ? "ativa" : ""}">${nome}${n !== "" ? `<span class="n ${id !== "falas" ? "alerta" : ""}">${n}</span>` : ""}</button>`).join("")}</nav>
    ${corpo}`;
  $("#detalhe").scrollTop = rolagem;
  religarBotao();
  if (S.tab === "radio") desenharCurva();
}

// ───────────────────────────────────────────── abas

function campo(rotulo, chave, valor, linhas = 0, extra = "") {
  const attrs = `data-campo="${esc(chave)}" ${extra}`;
  return `<label class="campo"><span>${rotulo}</span>${linhas
    ? `<textarea rows="${linhas}" ${attrs}>${esc(valor || "")}</textarea>`
    : `<input type="text" value="${esc(valor || "")}" ${attrs}>`}</label>`;
}

function abaFicha(d) {
  const s = d.sheet;
  // a voz é uma só: a identidade do personagem, a mesma em todos os idiomas e tons
  const v0 = d.voice[s.languages[0]];
  const vozes = v0 ? `<div class="bloco"><h3>Voz <span class="fino">· identidade ${esc(v0.profile.name || "—")} · a mesma em todos os idiomas</span></h3>
      ${campo("Descrição da voz (em inglês: idade, gênero, timbre, ritmo, atitude)", "voz:identity:instruct", v0.profile.instruct, 2)}
      ${campo("Frase de referência, dita em tom calmo (curta, 5–15 s, que não seja uma fala do jogo)", "voz:identity:ref_text", v0.profile.ref_text, 2)}
      <p class="nota">A identidade é o timbre do personagem: todas as falas, em todos os tons e idiomas, saem dela. Uma identidade que já existe nunca é alterada: para a descrição nova valer, peça “Outra voz” na aba Voz.</p></div>` : "";
  return `<div class="bloco"><h3>Quem é</h3>
      <div class="duas">${campo("Nome", "name", s.name)}${campo("Cargo", "role", s.role)}</div>
      <div class="duas">${campo("Equipe (fictícia)", "team", s.team)}${campo("Conceito, em uma frase", "concept", s.concept)}</div>
      ${campo("Personalidade", "personality", s.personality, 3)}
      ${campo("Jeito de falar", "speech_style", s.speech_style, 3)}
    </div>
    <div class="bloco"><h3>Aparência</h3>
      ${campo("Descrição visual para o gerador de imagens (em inglês; só a aparência — sem marcas, texto ou logotipo)", "look", s.look, 6)}
      <p class="nota">Mudar a aparência não refaz nada sozinho: depois, gere o retrato neutro de novo na aba Retratos.</p>
      <div class="acoes"><input type="text" id="ajuste" placeholder="ou peça um ajuste em uma frase: “cabelo mais curto”, “sem toalha”…" style="flex:1">
        <button class="botao" data-act="ajustar">Ajustar com o Claude</button></div>
    </div>${vozes}`;
}

function abaRetratos(d) {
  const neutro = d.portraits.find((x) => x.base) || {};
  const faltam = d.portraits.filter((x) => !x.base && (!x.exists || x.stale));
  const cortados = d.portraits.filter((x) => x.cut.length && x.exists);
  const cards = d.portraits.map((x) => {
    const selos = [
      x.base ? `<span class="selo">base</span>` : "",
      x.base && x.exists ? (d.neutral_approved ? `<span class="selo ok">aprovado</span>` : `<span class="selo meio">esperando aprovação</span>`) : "",
      x.stale ? `<span class="selo meio" title="Foi desenhada a partir de um neutro que já mudou">de um neutro antigo</span>` : "",
      x.cut.length ? `<span class="selo mal" title="A figura tem de caber inteira no quadro">cortado: ${esc(x.cut.join(", "))}</span>` : "",
    ].join("");
    const botoes = x.base
      ? `<button class="botao mini pago" data-act="neutro">${x.exists ? "Gerar outro" : "Gerar o neutro"}</button>
         ${x.exists ? `<button class="botao mini" data-act="aprovar-neutro" data-v="${d.neutral_approved ? 0 : 1}">${d.neutral_approved ? "Desaprovar" : "Aprovar"}</button>` : ""}`
      : `<button class="botao mini pago" data-act="expressao" data-id="${esc(x.name)}" ${neutro.exists && d.neutral_approved ? "" : "disabled"}>${x.exists ? "Refazer" : "Gerar"}</button>`;
    return `<div class="retrato ${x.cut.length ? "cortado" : ""}">
      <div class="img">${x.url ? `<img src="${esc(x.url)}" alt="${esc(x.name)}" loading="lazy">` : "sem imagem"}</div>
      <div class="tit">${esc(x.name)} ${selos}</div>
      <div class="desc">${esc(x.description)}</div>
      <div class="acoes">${botoes}</div>
    </div>`;
  }).join("");
  return `
    ${d.portrait_warning ? `<div class="erro">${esc(d.portrait_warning)}</div>` : ""}
    ${d.look_changed ? `<div class="alerta">A aparência da ficha mudou depois do retrato neutro: gere o neutro de novo para ela valer.</div>` : ""}
    ${cortados.length ? `<div class="erro">${cortados.length} retrato(s) com a figura cortada pela borda (${esc(cortados.map((x) => x.name).join(", "))}). O retrato tem de mostrar a figura inteira: refaça os marcados em vermelho.</div>` : ""}
    <div class="bloco"><h3>Expressões <span class="fino">· ${esc(d.image.provider)} · ${esc(d.image.model)} · cada imagem é uma chamada paga à API</span></h3>
      <p class="nota">Primeiro o retrato neutro; você aprova; as outras expressões são redesenhadas a partir dele, para o personagem ser o mesmo em todas.
      A figura fica inteira dentro do quadro (só a borda de baixo corta, no quadril); a linha tracejada é o limite da tela.</p>
      <div class="acoes">
        <button class="botao pago" data-act="restantes" ${faltam.length && neutro.exists && d.neutral_approved ? "" : "disabled"}>Gerar as ${faltam.length} expressões que faltam</button>
        <button class="botao" data-act="reenquadrar" ${neutro.exists ? "" : "disabled"} title="Reduz a figura do neutro para sobrar espaço para os gestos; as expressões precisam ser refeitas depois">Dar espaço ao neutro</button>
        <button class="botao" data-act="harmonizar" ${neutro.exists ? "" : "disabled"} title="Mesma tela, mesma escala, cores iguais às do neutro — sem custo">Refazer o pós-processamento</button>
        ${d.contact_sheet ? `<a class="botao" href="${esc(d.contact_sheet)}" target="_blank" rel="noopener">Folha de contato</a>` : ""}
      </div>
      <div class="grade">${cards}</div>
    </div>`;
}

function botaoTocar(url, rotulo, duracao) {
  if (!url) return `<button class="tocar" disabled>${esc(rotulo)}</button>`;
  return `<button class="tocar" data-act="tocar" data-src="${esc(url)}">▶ ${esc(rotulo)}${duracao ? ` ${Number(duracao).toFixed(1)} s` : ""}</button>`;
}

function medida(t) {
  const m = t.delta;
  if (!m) return `<span class="nota">${t.tone === "calm" ? "é o tom de base" : "sem medida ainda"}</span>`;
  const sinal = (v, casas = 1) => (v > 0 ? "+" : "") + Number(v).toFixed(casas);
  return `altura <b>${sinal(m.f0_median_st)} st</b> · variação <b>${sinal(m.f0_range_st)} st</b><br>agudos <b>${sinal(m.high_ratio, 2)}</b> · volume <b>${sinal(m.level_db)} dB</b> · ritmo <b>${sinal(m.rate_pct, 0)}%</b>`;
}

function abaVoz(d) {
  const sec = S.state.meta.seconds_per_audio;
  const blocos = d.sheet.languages.map((lang) => {
    const v = d.voice[lang];
    if (!v) return "";
    const c = v.counts;
    const faltam = c.falta + c.antigo + c.problema;
    const novos = v.tones.reduce((n, t) => n + (t.sample ? (t.tone !== "calm" ? 2 : 1) : 0), 0);
    const tb = v.timbre;
    const linhas = v.tones.map((t) => `<tr>
        <td><b>${esc(t.label)}</b><div class="nota">${t.lines} falas${t.gain_db ? ` · +${t.gain_db} dB` : ""}</div></td>
        <td><div class="nota">${esc(t.instruct || "—")}</div></td>
        <td>${esc(t.text || "—")}<div class="nota">${esc(t.sample || "")}</div></td>
        <td>${botaoTocar(t.audio && t.audio.status === "ok" ? t.audio.url : null, "no tom", t.audio && t.audio.duration)}
            ${t.tone !== "calm" ? botaoTocar(t.calm_url, "calma") : ""}
            <div class="nota">${t.audio && t.audio.seed != null ? `no tom: seed ${t.audio.seed}${t.audio.seed_manual ? " (manual)" : ""}` : ""}${t.tone !== "calm" && t.calm_seed != null ? ` · calma: seed ${t.calm_seed}` : ""}
            ${t.sample ? `<button class="botao mini" data-act="refazer-audio" data-id="${esc(t.sample)}" data-lang="${esc(lang)}" data-seed="${t.audio && t.audio.seed != null ? t.audio.seed : ""}" title="Gerar esta amostra de novo — dá para escolher o seed">↻</button>` : ""}</div></td>
        <td class="medida">${medida(t)}</td>
      </tr>`).join("");
    return `<div class="bloco"><h3>Voz em ${esc(lang)} <span class="fino">· identidade ${esc(v.profile.name || "—")}</span>
        ${v.approved ? `<span class="selo ok">aprovada</span>` : `<span class="selo meio">esperando aprovação</span>`}</h3>
      ${v.busy ? `<div class="alerta">${esc(v.busy)}</div>` : ""}
      ${v.description_changed ? `<div class="alerta">A descrição da voz mudou na ficha depois que esta identidade foi criada: peça “Outra voz” para ela valer.</div>` : ""}
      <p class="nota">Uma voz só (a identidade do personagem) em todas as falas; a emoção vem da instrução do tom de cada fala.
        Ouça a mesma fala “no tom” e “calma”: a diferença tem de ser clara, e tem de ser a mesma pessoa falando.
        ${v.reference ? botaoTocar(v.reference, "referência da identidade") : ""}</p>
      ${tb ? `<p class="nota">Timbre (similaridade com a identidade, ${esc(tb.judge || "")}, limiar ${Number(tb.limit).toFixed(2)}): ${tb.n} áudios · mín <b>${Number(tb.min).toFixed(2)}</b> · média <b>${Number(tb.mean).toFixed(2)}</b>${tb.below.length ? ` · <span class="msg-erro">${tb.below.length} abaixo do limiar: ${esc(tb.below.slice(0, 6).join(", "))}${tb.below.length > 6 ? "…" : ""}</span>` : ""}</p>` : ""}
      <table class="tons"><tr><th>Tom</th><th>Instrução de emoção</th><th>Fala de amostra</th><th>Ouvir</th><th>Medido (tom − calma)</th></tr>${linhas}</table>
      <div class="acoes">
        ${v.samples_to_make ? `<button class="botao primario" data-act="amostras" data-lang="${esc(lang)}" data-n="${v.samples_to_make}">Gerar ${v.samples_to_make} amostras</button>` : ""}
        <button class="botao" data-act="aprovar-voz" data-lang="${esc(lang)}" data-v="${v.approved ? 0 : 1}">${v.approved ? "Desaprovar" : "Aprovar esta voz"}</button>
        <button class="botao" data-act="outra-voz" data-lang="${esc(lang)}" data-n="${novos}">Outra voz</button>
        <button class="botao primario" data-act="faltantes" data-lang="${esc(lang)}" data-n="${faltam}" ${faltam && v.approved ? "" : "disabled"}>Gerar os ${faltam} áudios que faltam (≈${Math.max(1, Math.round(faltam * sec / 60))} min)</button>
      </div>
      <div class="seed-base"><label>seed base da ficha (gerações em lote e falas novas)
          <input type="number" min="0" max="4294967295" step="1" id="seed-base-${esc(lang)}" value="${d.voice_seed}"></label>
        <button class="botao mini" data-act="seed-base" data-lang="${esc(lang)}">Salvar</button>
        <span class="nota">${esc(SEED_AJUDA)}</span></div>
      <p class="nota">${c.ok} de ${d.lines.length} falas com áudio atual · ${c.antigo} de outra voz, outro tom ou outro texto · ${c.falta} sem áudio${c.problema ? ` · ${c.problema} com problema` : ""}${c.sem_texto ? ` · ${c.sem_texto} sem versão falada` : ""}</p>
    </div>`;
  }).join("");
  return blocos || `<p class="vazio">A ficha não tem idiomas.</p>`;
}

function abaFalas(d) {
  const meta = S.state.meta;
  const contagem = {};
  for (const ln of d.lines) contagem[ln.category] = (contagem[ln.category] || 0) + 1;
  const retrato = {};
  for (const x of d.portraits) retrato[x.name] = x.url;
  const expressoes = d.portraits.map((x) => x.name);
  const cats = Object.entries(meta.categories).map(([id, nome]) => `<button data-act="cat" data-id="${id}" class="${S.cat === id ? "ativa" : ""}">${esc(nome)} <span class="fino">${contagem[id] || 0}</span></button>`).join("");
  const opcoes = (lista, atual, rotulos = {}) => lista.map((v) => `<option value="${esc(v)}" ${v === atual ? "selected" : ""}>${esc(rotulos[v] || v)}</option>`).join("");
  const semFalada = d.lines.filter((ln) => Object.values(ln.audio).some((a) => a.status === "sem_texto")).length;
  const falas = d.lines.filter((ln) => ln.category === S.cat).map((ln) => {
    const idiomas = d.sheet.languages.map((lang) => {
      const a = ln.audio[lang] || { status: "falta" };
      const [nome, classe] = STATUS_AUDIO[a.status] || [a.status, "meio"];
      const falada = ln.needs_spoken || (ln.spoken && ln.spoken[lang])
        ? `<textarea class="falada" rows="1" placeholder="versão falada (o que a voz diz, sem {variáveis})" data-fala="${esc(ln.id)}" data-chave="spoken:${esc(lang)}">${esc((ln.spoken || {})[lang] || "")}</textarea>` : "";
      return `<div class="idioma"><span class="sigla">${esc(lang)}</span>
        <div><textarea rows="2" data-fala="${esc(ln.id)}" data-chave="text:${esc(lang)}">${esc(ln.text[lang] || "")}</textarea>${falada}</div>
        <div class="som"><span class="selo ${classe}" title="${esc(a.problem || a.warning || "")}">${esc(nome)}${a.warning ? " ⚠" : ""}</span>
          ${botaoTocar(a.url, "ouvir", a.duration)}
          ${seedSelo(a)}
          <button class="botao mini" data-act="refazer-audio" data-id="${esc(ln.id)}" data-lang="${esc(lang)}" data-seed="${a.seed ?? ""}" title="Gerar este áudio de novo — dá para escolher o seed" ${a.status === "sem_texto" ? "disabled" : ""}>↻</button></div>
      </div>`;
    }).join("");
    const tomAuto = d.tones[d.expression_tone[ln.expression] || "calm"] || "calmo";
    return `<div class="fala">
      <div><div class="mini-retrato" style="${retrato[ln.expression] ? `background-image:url('${esc(retrato[ln.expression])}')` : ""}"></div><div class="id">${esc(ln.id)}</div></div>
      <div>
        <div class="topo-fala">
          <label><span>categoria</span><select data-fala="${esc(ln.id)}" data-chave="category">${opcoes(Object.keys(meta.categories), ln.category, meta.categories)}</select></label>
          <label><span>gatilho do jogo</span><select data-fala="${esc(ln.id)}" data-chave="event">${opcoes(meta.events, ln.event)}</select></label>
          <label><span>expressão do retrato</span><select data-fala="${esc(ln.id)}" data-chave="expression">${opcoes(expressoes.includes(ln.expression) ? expressoes : [...expressoes, ln.expression], ln.expression)}</select></label>
          <label><span>tom da voz</span><select data-fala="${esc(ln.id)}" data-chave="tone"><option value="">automático (${esc(tomAuto)})</option>${opcoes(Object.keys(d.tones), ln.tone_fixed, d.tones)}</select></label>
          <button class="botao mini" data-act="remover-fala" data-id="${esc(ln.id)}" title="Remove a fala e os áudios dela">Remover</button>
        </div>
        ${idiomas}
        <div class="idioma"><span class="sigla">pt</span><div><textarea rows="1" placeholder="tradução (não é falada)" data-fala="${esc(ln.id)}" data-chave="text:pt">${esc(ln.text.pt || "")}</textarea></div><div class="som"></div></div>
      </div>
    </div>`;
  }).join("");
  return `<div class="cats">${cats}</div>
    <div class="acoes">
      <button class="botao" data-act="nova-fala">+ Fala em ${esc(meta.categories[S.cat])}</button>
      <select id="quantas" style="width:auto"><option>3</option><option selected>5</option><option>8</option></select>
      <button class="botao" data-act="mais-falas">Pedir falas ao Claude</button>
      ${semFalada ? `<button class="botao" data-act="faladas">Versões faladas de ${semFalada} falas com {variáveis} (Claude)</button>` : ""}
      <span class="nota">Os campos salvam ao sair deles. Mudar o texto ou o tom deixa o áudio “antigo” até ser gerado de novo.</span>
    </div>
    ${falas || `<p class="vazio">Nenhuma fala nesta categoria.</p>`}`;
}

function abaExportar(d) {
  const r = d.last_check;
  return `<div class="bloco"><h3>Exportar para o jogo</h3>
      <p class="nota">Grava <code>assets/engineers/${esc(d.id)}/engineer.json</code> (o que o jogo lê) e a lista <code>assets/engineers/index.json</code>, e confere:
        retratos (inclusive se algum está cortado pela borda), falas por categoria e um áudio válido, da voz atual, para cada fala.</p>
      <div class="acoes"><button class="botao primario" data-act="exportar">Exportar e conferir</button>
        <span class="nota">${d.exported ? `última exportação: ${new Date(d.exported_at).toLocaleString("pt-BR")}` : "ainda não exportado"}</span></div>
    </div>
    ${r ? `<div class="bloco"><h3>Resultado ${r.complete ? `<span class="selo ok">completo</span>` : `<span class="selo meio">incompleto</span>`} <span class="fino">· ${esc(r.at.replace("T", " "))}</span></h3><pre class="conferir">${esc(r.text)}</pre></div>` : ""}`;
}

// ───────────────────────────────────────────── ações

async function salvarCampo(el) {
  const id = S.sel;
  try {
    if (el.dataset.campo) {
      const chave = el.dataset.campo;
      if (chave.startsWith("voz:")) {
        const [, lang, nome] = chave.split(":");
        await api("POST", `/api/engineers/${id}/sheet`, { voice: { [lang]: { [nome]: el.value } } });
      } else {
        await api("POST", `/api/engineers/${id}/sheet`, { fields: { [chave]: el.value } });
      }
    } else if (el.dataset.fala) {
      const [campoNome, lang] = el.dataset.chave.split(":");
      const body = lang ? { [campoNome]: { [lang]: el.value } } : { [campoNome]: el.value };
      await api("POST", `/api/engineers/${id}/lines/${el.dataset.fala}`, body);
    } else {
      return;
    }
    el.classList.add("salvo");
    setTimeout(() => el.classList.remove("salvo"), 900);
    S.detail = await api("GET", `/api/engineers/${id}`);     // os selos mudam (áudio antigo, tom…)
    if (el.tagName === "SELECT") desenharDetalhe(true); else S.pending = true;
  } catch (err) {
    aviso(err.message);
  }
}

// ───────────────────────────────────────────── seed

const SEED_AJUDA = "O seed fixa o sorteio da geração: o mesmo seed com o MESMO texto repete o áudio. Com texto "
  + "diferente ele não garante a mesma entonação, só o mesmo ponto de partida do sorteio.";

function seedSelo(a) {
  if (a.seed == null) return "";
  return `<span class="nota seed" title="${esc(SEED_AJUDA)}">seed ${esc(a.seed)}${a.seed_manual ? " (manual)" : ""}</span>`;
}

let seedCampos = 0;
function campoSeed(valor, rotulo, sortear) {
  const id = `seed-campo-${++seedCampos}`;
  return `<label class="campo"><span>${esc(rotulo)}</span>
      <span class="seed-linha"><input type="number" name="seed" id="${id}" min="0" max="4294967295" step="1" value="${esc(valor)}">
      ${sortear ? `<button type="button" class="botao mini" data-act="sortear-seed" data-alvo="${id}">Sortear</button>` : ""}</span></label>
    <p class="nota">${esc(SEED_AJUDA)}</p>`;
}

function lerSeed(texto) {
  const n = Number(String(texto ?? "").trim());
  if (!Number.isInteger(n) || n < 0 || n > 4294967295) {
    aviso("O seed é um número inteiro de 0 a 4294967295.");
    return null;
  }
  return n;
}

// ───────────────────────────────────────────── tocar (com a voz de rádio do jogo, radio.js)

/** As características da voz de rádio em uso: as da ficha aberta (a aba Rádio mexe nelas na hora). */
function radioAtual() {
  return S.detail && S.detail.radio ? S.detail.radio : Radio.DEFAULT;
}

let botaoTocando = null;
let vezTocando = 0;             // muda a cada "tocar": o fim de uma fala antiga não mexe na nova
const mesmoBotao = (a, b) => !!a && !!b && a.dataset.src === b.dataset.src && (a.dataset.radio || "") === (b.dataset.radio || "");
function soltarBotao() {
  if (botaoTocando) botaoTocando.classList.remove("tocando");
  botaoTocando = null;
}
function tocar(botao) {
  const mesmo = mesmoBotao(botaoTocando, botao);
  Radio.stop();                 // (chama o fim da anterior, que solta o botão)
  soltarBotao();
  if (mesmo) return;            // clicar de novo no que está tocando = parar
  const vez = ++vezTocando;
  botaoTocando = botao;
  botao.classList.add("tocando");
  const src = botao.dataset.src;
  const radio = botao.dataset.radio ? botao.dataset.radio === "1" : S.radio.on;
  const repetir = botao.dataset.radio === "1";          // (o "com rádio" da aba Rádio pode repetir a fala)
  const tocarUma = () => Radio.play(src, { radio, params: radioAtual(), onend: (natural) => {
    if (vez !== vezTocando) return;
    if (natural && repetir && S.radio.loop && S.tab === "radio") {
      return setTimeout(() => { if (vez === vezTocando && botaoTocando) tocarUma().catch(() => soltarBotao()); }, 450);
    }
    soltarBotao();
  } });
  tocarUma().catch((err) => { soltarBotao(); aviso("Não consegui tocar: " + err.message); });
}
/** Depois de redesenhar a página: o botão da fala que está tocando é outro elemento. */
function religarBotao() {
  if (!botaoTocando || document.contains(botaoTocando)) return;
  const novo = [...document.querySelectorAll("#detalhe .tocar")].find((b) => mesmoBotao(b, botaoTocando));
  if (novo) { novo.classList.add("tocando"); botaoTocando = novo; }
}

/** Barra da voz de rádio: aparece em todas as abas do engenheiro. */
function painelRadio(d) {
  return `<div class="radio-ctl">
    <label class="radio-liga"><input type="checkbox" id="radio-on" ${S.radio.on ? "checked" : ""}> ouvir as falas com a voz de rádio</label>
    <button class="botao mini" data-act="radio-ab" title="Toca uma fala de exemplo sem rádio e depois com a voz de rádio atual">▶ sem rádio × com rádio</button>
    ${S.tab === "radio" ? "" : `<button class="botao mini" data-act="aba" data-id="radio">Ajustar a voz de rádio…</button>`}
    <span class="nota">${d.radio_custom ? "voz de rádio ajustada nesta ficha" : "voz de rádio padrão (Rádio de equipe)"}</span>
  </div>`;
}

// ───────────────────────────────────────────── aba Rádio: as características da voz de rádio

function valorRadio(f, v) {
  const n = Number(v);
  if (f.unit === "Hz") return `${Math.round(n)} Hz`;
  if (f.unit === "dB") return `${n > 0 ? "+" : ""}${n.toFixed(1).replace(".", ",")} dB`;
  return `${Math.round(n * 100)}%`;
}

/** As falas com áudio pronto, para o preview da aba Rádio: [{id, texto, url}] do idioma escolhido. */
function falasComAudio(d, lang) {
  return d.lines.filter((ln) => ln.audio[lang] && ln.audio[lang].url && ln.audio[lang].status !== "falta")
    .map((ln) => ({ id: ln.id, texto: (ln.text && (ln.text[lang] || ln.text.pt)) || ln.id, url: ln.audio[lang].url }));
}

function abaRadio(d) {
  const spec = d.radio_spec, r = d.radio;
  const langs = d.sheet.languages || [];
  if (!langs.includes(S.radio.lang)) S.radio.lang = langs[0] || null;
  const falas = S.radio.lang ? falasComAudio(d, S.radio.lang) : [];
  if (!falas.some((f) => f.id === S.radio.line)) S.radio.line = (falas.find((f) => /^(pit_call|grid|lap_complete)/.test(f.id)) || falas[0] || {}).id || null;
  const fala = falas.find((f) => f.id === S.radio.line);
  const igual = (vals) => spec.fields.every((f) => Math.abs(Number(vals[f.key]) - Number(r[f.key])) < 1e-6);
  const grupos = [];
  for (const f of spec.fields) {
    let g = grupos.find((x) => x.nome === f.group);
    if (!g) grupos.push(g = { nome: f.group, campos: [] });
    g.campos.push(f);
  }
  const sobre = { Faixa: "a banda de frequências que passa", Timbre: "o equilíbrio entre grave e agudo dentro da banda",
    Sujeira: "distorção e compressão do sinal", Canal: "os ruídos do canal e o volume" };
  return `<div class="bloco"><h3>Voz de rádio <span class="fino">· como as falas de ${esc(d.sheet.name || d.id)} soam no rádio do jogo</span></h3>
      <p class="nota">Arraste os controles ouvindo uma fala: o som muda na hora. Ao soltar, o ajuste é salvo na ficha e já vale no jogo na próxima corrida (não precisa exportar).</p>
      <div class="radio-ouvir">
        <select id="radio-lang" title="Idioma da fala">${langs.map((l) => `<option value="${esc(l)}" ${l === S.radio.lang ? "selected" : ""}>${esc(l)}</option>`).join("")}</select>
        <select id="radio-line" title="Fala usada para ouvir">${falas.map((f) => `<option value="${esc(f.id)}" ${f.id === S.radio.line ? "selected" : ""}>${esc(f.id)} — ${esc(f.texto.slice(0, 70))}</option>`).join("")}</select>
        ${fala ? `<button class="tocar" data-act="tocar" data-radio="1" data-src="${esc(fala.url)}">▶ com rádio</button>
          <button class="tocar" data-act="tocar" data-radio="0" data-src="${esc(fala.url)}">▶ sem rádio</button>`
          : `<span class="nota">Nenhuma fala com áudio neste idioma ainda: gere as vozes na aba Voz.</span>`}
        <label><input type="checkbox" id="radio-loop" ${S.radio.loop ? "checked" : ""}> repetir enquanto ajusto</label>
      </div>
      <h4 class="radio-sub">Predefinições</h4>
      <div class="radio-presets">${spec.presets.map((p) => `<button class="botao ${igual(p.values) ? "primario" : ""}" data-act="radio-preset" data-id="${esc(p.id)}" title="${esc(p.about)}">${esc(p.name)}</button>`).join("")}</div>
      <canvas id="radio-curva" width="860" height="170" title="O que passa de cada frequência (banda e timbre)"></canvas>
      <p class="nota">Graves à esquerda, agudos à direita. A linha é quanto de cada frequência passa (corte de graves, corte de agudos e timbre); a faixa clara é a região da voz que mais pesa para soar aguda (2 a 5 kHz).</p>
    </div>
    <div class="radio-grupos">${grupos.map((g) => `<div class="bloco"><h3>${esc(g.nome)} <span class="fino">· ${esc(sobre[g.nome] || "")}</span></h3>
      ${g.campos.map((f) => `<div class="radio-linha">
          <label for="rp-${f.key}">${esc(f.label)}</label>
          <input type="range" class="radio-par" id="rp-${f.key}" data-key="${f.key}" min="${f.min}" max="${f.max}" step="${f.step}" value="${r[f.key]}">
          <b id="rv-${f.key}">${valorRadio(f, r[f.key])}</b>
          <button class="botao mini" data-act="radio-um" data-key="${f.key}" title="Voltar este controle ao padrão (${valorRadio(f, spec.default[f.key])})">↺</button>
          <span class="nota">${esc(f.help)}</span>
        </div>`).join("")}</div>`).join("")}</div>
    <div class="bloco"><div class="acoes">
        <button class="botao" data-act="radio-preset" data-id="equipe">Voltar tudo ao padrão</button>
        <button class="botao" data-act="radio-todos">Copiar estes ajustes para os outros engenheiros</button>
        <span class="nota" id="radio-salvo">${d.radio_custom ? "ajustes salvos na ficha" : "usando o padrão (nada salvo ainda)"}</span>
      </div>
      <p class="nota">O preview do navegador é uma aproximação: o equalizador e o compressor do jogo não são idênticos. Confira o resultado final numa corrida.</p></div>`;
}

/** A curva de resposta (banda + timbre) no canvas da aba Rádio. */
function desenharCurva() {
  const cv = $("#radio-curva");
  if (!cv) return;
  const g = cv.getContext("2d"), W = cv.width, H = cv.height;
  const estilo = getComputedStyle(document.documentElement);
  const cor = (nome) => estilo.getPropertyValue(nome).trim();
  const F0 = 50, F1 = 12000, D0 = -36, D1 = 15;
  const x = (f) => Math.log(f / F0) / Math.log(F1 / F0) * W;
  const y = (v) => (1 - (Math.min(Math.max(v, D0), D1) - D0) / (D1 - D0)) * H;
  g.clearRect(0, 0, W, H);
  g.fillStyle = cor("--painel-2"); g.fillRect(0, 0, W, H);
  g.fillStyle = "rgba(255, 90, 60, 0.10)"; g.fillRect(x(2000), 0, x(5000) - x(2000), H);
  g.font = "11px system-ui, sans-serif"; g.textBaseline = "top";
  g.strokeStyle = cor("--borda"); g.fillStyle = cor("--fraco"); g.lineWidth = 1;
  for (const f of [100, 200, 500, 1000, 2000, 5000, 10000]) {
    g.beginPath(); g.moveTo(x(f), 0); g.lineTo(x(f), H); g.stroke();
    g.fillText(f >= 1000 ? `${f / 1000} kHz` : `${f} Hz`, x(f) + 3, H - 14);
  }
  for (const v of [-24, -12, 0, 12]) {
    g.beginPath(); g.moveTo(0, y(v)); g.lineTo(W, y(v)); g.stroke();
    g.fillText(`${v > 0 ? "+" : ""}${v} dB`, 3, y(v) + 2);
  }
  const n = 240, freqs = new Float32Array(n);
  for (let i = 0; i < n; i++) freqs[i] = F0 * Math.pow(F1 / F0, i / (n - 1));
  let resp;
  try { resp = Radio.response(radioAtual(), freqs); } catch { return; }
  g.strokeStyle = cor("--acento"); g.lineWidth = 2.5; g.beginPath();
  for (let i = 0; i < n; i++) { if (i) g.lineTo(x(freqs[i]), y(resp[i])); else g.moveTo(x(freqs[i]), y(resp[i])); }
  g.stroke();
}

/** Grava as características da aba Rádio na ficha (e no jogo). `todos`: copia para os outros. */
async function salvarRadio(todos = false) {
  if (!S.sel || !S.detail) return;
  S.radio.saving += 1;
  try {
    const res = await api("POST", `/api/engineers/${S.sel}/sheet`, { radio: S.detail.radio, radio_all: todos });
    S.detail.radio_custom = true;
    const salvo = $("#radio-salvo");
    if (salvo) salvo.textContent = `ajustes salvos na ficha · ${new Date().toLocaleTimeString("pt-BR")}`;
    if (todos) aviso(res.copied && res.copied.length ? `Copiado para: ${res.copied.join(", ")}.` : "Não há outro engenheiro para receber os ajustes.", true);
  } catch (err) {
    aviso(err.message);
  } finally {
    S.radio.saving -= 1;
  }
}

/** Uma fala com áudio pronto para o "sem rádio × com rádio" (de preferência uma instrução firme). */
function falaExemplo(d) {
  const langs = d.sheet.languages || [];
  const com = (ln) => langs.map((l) => ln.audio[l]).find((a) => a && a.status === "ok" && a.url);
  const linhas = [...d.lines].sort((a, b) => (a.tone === "firm" ? 0 : 1) - (b.tone === "firm" ? 0 : 1));
  for (const ln of linhas) { const a = com(ln); if (a) return a.url; }
  return null;
}

document.addEventListener("input", (ev) => {
  const el = ev.target;
  if (!el.classList || !el.classList.contains("radio-par") || !S.detail) return;
  const f = S.detail.radio_spec.fields.find((x) => x.key === el.dataset.key);
  if (!f) return;
  S.detail.radio = { ...S.detail.radio, [f.key]: Number(el.value) };
  const val = $(`#rv-${f.key}`);
  if (val) val.textContent = valorRadio(f, el.value);
  Radio.update(S.detail.radio);              // o que está tocando muda na hora
  desenharCurva();
});
document.addEventListener("change", (ev) => {
  const el = ev.target;
  if (el.id === "radio-on") {
    S.radio.on = el.checked;
    localStorage.setItem("speedoru-studio-radio", el.checked ? "1" : "0");
  } else if (el.id === "radio-loop") {
    S.radio.loop = el.checked;
  } else if (el.id === "radio-line" || el.id === "radio-lang") {
    if (el.id === "radio-lang") { S.radio.lang = el.value; S.radio.line = null; } else S.radio.line = el.value;
    Radio.stop();
    desenharDetalhe(true);
  } else if (el.classList && el.classList.contains("radio-par")) {
    salvarRadio();
  }
});

const IMAGEM = (rotulo) => ({
  titulo: rotulo,
  texto: (n) => `Vai gerar ${n} imagem(ns) pela API de imagens (${S.detail.image.provider}, ${S.detail.image.model}). Cada imagem é paga.`,
  nota: "Se uma imagem sair cortada pela borda, ela aparece marcada e quem decide refazer é você (outra imagem paga).",
  rotulo: "Gerar",
});

const ACOES = {
  abrir(el) { S.sel = el.dataset.id; localStorage.setItem("speedoru-studio-eng", S.sel); S.sig = ""; desenharLista(); return atualizar(); },
  aba(el) { S.tab = el.dataset.id; desenharDetalhe(true); },
  cat(el) { S.cat = el.dataset.id; desenharDetalhe(true); },
  tocar(el) { tocar(el); },
  async cancelar(el) { await api("POST", `/api/jobs/${el.dataset.id}/cancel`); return atualizar(); },

  async novo() {
    const r = await perguntar("Novo engenheiro", `
      <label class="campo"><span>Id (letras minúsculas, números ou _; vira o nome das pastas)</span><input type="text" name="id" placeholder="ex.: mirela" pattern="[a-z][a-z0-9_]{1,31}"></label>
      <label class="campo"><span>Direção: como é o personagem?</span><textarea name="direcao" rows="3" placeholder="ex.: uma estrategista jovem e nerd, fala rápido, obcecada por dados"></textarea></label>
      <label class="campo"><span>Falas por categoria</span><select name="por"><option>4</option><option>6</option><option selected>8</option><option>10</option></select></label>
      <p class="nota">O Claude Code escreve a ficha (nome, aparência, voz e as falas das 5 categorias). Não gera imagem nem áudio: isso você dispara depois, vendo o custo.</p>`, "Criar a ficha");
    if (!r) return;
    await api("POST", "/api/engineers", { id: r.id.trim(), direcao: r.direcao, por_categoria: Number(r.por) });
    aviso("Ficha na fila: o engenheiro aparece na lista quando o Claude terminar.", true);
    return atualizar();
  },
  async ajustar() {
    const frase = $("#ajuste").value.trim();
    if (!frase) return aviso("Escreva o ajuste em uma frase.");
    await api("POST", `/api/engineers/${S.sel}/jobs`, { kind: "look", frase });
    return atualizar();
  },

  neutro() { return tarefa({ kind: "portrait_neutral" }, { ...IMAGEM("Gerar o retrato neutro"), quantidade: 1 }); },
  expressao(el) { return tarefa({ kind: "portrait_one", expression: el.dataset.id }, { ...IMAGEM(`Gerar a expressão ${el.dataset.id}`), quantidade: 1 }); },
  restantes() {
    const n = S.detail.portraits.filter((x) => !x.base && (!x.exists || x.stale)).length;
    return tarefa({ kind: "portraits_rest" }, { ...IMAGEM("Gerar as expressões que faltam"), quantidade: n });
  },
  async "aprovar-neutro"(el) { await api("POST", `/api/engineers/${S.sel}/approve`, { what: "neutral", value: el.dataset.v === "1" }); return carregarDetalhe(); },
  reenquadrar() { return tarefa({ kind: "reframe" }); },
  harmonizar() { return tarefa({ kind: "harmonize" }); },

  amostras(el) {
    return tarefa({ kind: "voice_samples", lang: el.dataset.lang }, {
      titulo: `Vozes e amostras em ${el.dataset.lang}`, quantidade: Number(el.dataset.n), rotulo: "Gerar",
      texto: (n) => `Vai gerar ${n} áudios de amostra na GPU local (a mesma voz, um tom por fala; se ainda não houver identidade de voz, ela é criada antes).`,
      nota: "Sem custo em dinheiro; cada áudio leva uns 20 s, com a conferência do timbre. A identidade que já existe é reutilizada, nunca sobrescrita.",
    });
  },
  "outra-voz"(el) {
    return tarefa({ kind: "voice_new", lang: el.dataset.lang }, {
      titulo: `Outra voz em ${el.dataset.lang}`, quantidade: Number(el.dataset.n), rotulo: "Criar outra voz",
      texto: (n) => `Vai criar uma identidade de voz NOVA (pela descrição da ficha, com outra seed; quem cria é o servidor de voz, se tiver o modelo VoiceDesign, ou o servidor de modelos do assets-pipeline) e gerar ${n} áudios de amostra na GPU local.`,
      nota: "A identidade anterior fica guardada ao lado (voice_identity_<data>.*). Os áudios já gerados passam a contar como “antigos”.",
    });
  },
  async "aprovar-voz"(el) { await api("POST", `/api/engineers/${S.sel}/approve`, { what: "voice", lang: el.dataset.lang, value: el.dataset.v === "1" }); return carregarDetalhe(); },
  faltantes(el) {
    const sec = S.state.meta.seconds_per_audio;
    return tarefa({ kind: "voice_missing", lang: el.dataset.lang }, {
      titulo: `Gerar os áudios que faltam em ${el.dataset.lang}`, quantidade: Number(el.dataset.n), rotulo: "Gerar",
      texto: (n) => `Vai gerar ${n} áudios na GPU local (≈${Math.max(1, Math.round(n * sec / 60))} min).`,
      nota: "Sem custo em dinheiro. Dá para cancelar no meio: o que já foi gerado fica.",
      extra: campoSeed(S.detail.voice_seed, "Seed base (vale para todas as falas deste lote e fica gravado na ficha)", false),
      coletar: (f) => { const n = lerSeed(f.seed); return n === null ? null : { seed: n }; },
    });
  },
  async "refazer-audio"(el) {
    const atual = el.dataset.seed !== "" ? Number(el.dataset.seed) : S.detail.voice_seed;
    const r = await perguntar(`Gerar de novo: ${el.dataset.id} [${el.dataset.lang}]`,
      `<p>O áudio atual foi gerado com o seed <b>${el.dataset.seed !== "" ? esc(el.dataset.seed) : "—"}</b> (o seed base da ficha é ${S.detail.voice_seed}).</p>`
      + campoSeed(atual, "Seed que será usado", true)
      + `<p class="nota">Com seed escolhido, a fala é gerada uma vez só, exatamente com ele: se o timbre ou o silêncio sair fora do limite, o áudio fica e aparece o aviso — aí é aceitar, ou gerar com outro seed.</p>`,
      "Gerar com este seed");
    if (!r) return;
    const seed = lerSeed(r.seed);
    if (seed === null) return;
    return tarefa({ kind: "voice_line", lang: el.dataset.lang, line: el.dataset.id, seed });
  },
  "sortear-seed"(el) {
    const campo = $("#" + el.dataset.alvo);
    if (campo) campo.value = Math.floor(Math.random() * 2147483647);
  },
  async "seed-base"(el) {
    const n = lerSeed($("#seed-base-" + el.dataset.lang).value);
    if (n === null) return;
    await api("POST", `/api/engineers/${S.sel}/sheet`, { voice_seed: n });
    aviso(`Seed base salvo na ficha: ${n}.`, true);
    return carregarDetalhe();
  },

  async "nova-fala"() { await api("POST", `/api/engineers/${S.sel}/lines`, { category: S.cat }); return carregarDetalhe(); },
  async "remover-fala"(el) {
    const ok = await perguntar("Remover a fala", `<p>Remover <b>${esc(el.dataset.id)}</b> e os áudios dela?</p>`, "Remover");
    if (!ok) return;
    await api("DELETE", `/api/engineers/${S.sel}/lines/${el.dataset.id}`);
    return carregarDetalhe();
  },
  "mais-falas"() { return tarefa({ kind: "more_lines", category: S.cat, quantidade: Number($("#quantas").value) }); },
  faladas() { return tarefa({ kind: "faladas" }); },

  "radio-ab"() {
    const url = falaExemplo(S.detail);
    if (!url) return aviso("Ainda não há nenhuma fala com áudio para comparar.");
    soltarBotao();
    aviso("Tocando sem rádio… e depois com a voz de rádio atual.", true);
    return Radio.play(url, { radio: false, onend: (natural) => { if (natural) setTimeout(() => {
      Radio.play(url, { radio: true, params: radioAtual() }).catch((err) => aviso(err.message));
    }, 350); } });
  },
  "radio-preset"(el) {
    const p = S.detail.radio_spec.presets.find((x) => x.id === el.dataset.id);
    if (!p) return;
    S.detail.radio = { ...p.values };
    Radio.update(S.detail.radio);
    desenharDetalhe(true);
    return salvarRadio();
  },
  "radio-um"(el) {
    const key = el.dataset.key;
    S.detail.radio = { ...S.detail.radio, [key]: S.detail.radio_spec.default[key] };
    Radio.update(S.detail.radio);
    desenharDetalhe(true);
    return salvarRadio();
  },
  async "radio-todos"() {
    const outros = (S.state.engineers || []).filter((e) => e.id !== S.sel).map((e) => e.name || e.id);
    if (!outros.length) return aviso("Não há outro engenheiro.");
    const ok = await perguntar("Copiar a voz de rádio", `<p>Os ajustes de voz de rádio desta ficha vão substituir os de: <b>${esc(outros.join(", "))}</b>.</p>`, "Copiar");
    if (!ok) return;
    return salvarRadio(true);
  },

  async exportar() {
    await api("POST", `/api/engineers/${S.sel}/export`);
    aviso("Exportado e conferido.", true);
    return carregarDetalhe();
  },
};

// ───────────────────────────────────────────── servidores de voz (onde as vozes são geradas)

function chipVoz(v) {
  const onde = `${v.name || "?"}`;
  const op = v.op && (v.op.state === "ligando" || v.op.state === "desligando") ? ` · ${v.op.state}…` : "";
  if (v.up) {
    const extra = [v.gpu, v.latency_ms != null ? `${v.latency_ms} ms` : "", v.busy ? "gerando" : ""].filter(Boolean).join(" · ");
    return `<button class="chip ok chip-botao" data-act="servidores" title="${esc(v.url)} — clique para trocar, ligar ou cadastrar">voz: ${esc(onde)} · ${esc(extra)}${esc(op)}</button>`;
  }
  const dica = v.can_start ? "desligado — clique para ligar" : "fora do ar — clique para ver";
  return `<button class="chip mal chip-botao" data-act="servidores" title="${esc(v.url)} ${esc(v.error || "")}">voz: ${esc(onde)} ${esc(dica)}${esc(op)}</button>`;
}

let servTimer = 0;
async function desenharServidores(msg) {
  const dlg = $("#servidores");
  let v;
  try {
    v = await api("GET", "/api/voice-servers");
  } catch (err) {
    $("#servidores-corpo").innerHTML = `<div class="erro">${esc(err.message)}</div>`;
    return;
  }
  S.servidores = v;
  const linhas = v.servers.map((s) => {
    const em = s.id === v.current;
    const op = s.op && Date.now() / 1000 - s.op.at < 600 ? s.op : null;
    const estado = s.up
      ? `<span class="selo ok">no ar</span> <span class="nota">${esc(s.gpu || "")} · ${s.latency_ms} ms${s.busy ? " · gerando" : ""}</span>`
      : `<span class="selo mal">fora do ar</span> <span class="nota">${esc(s.error || "")}</span>`;
    const opTxt = op ? `<div class="nota ${op.state === "erro" ? "msg-erro" : ""}">${esc(op.state === "ligando" ? "ligando…" : op.state === "desligando" ? "desligando…" : op.message)}</div>` : "";
    const ocupado = op && (op.state === "ligando" || op.state === "desligando");
    return `<tr class="${em ? "em-uso" : ""}">
      <td><b>${esc(s.name)}</b>${em ? ` <span class="selo ok">em uso</span>` : ""}<div class="nota">${esc(s.id)}${s.ssh ? ` · ssh ${esc(s.ssh)}` : ""}</div></td>
      <td><code>${esc(s.address || "—")}</code></td>
      <td>${estado}${opTxt}</td>
      <td class="acoes-srv">
        ${em ? "" : `<button type="button" class="botao mini primario" data-act="srv" data-op="select" data-id="${esc(s.id)}" ${v.fixed_url ? "disabled" : ""}>Usar</button>`}
        <button type="button" class="botao mini" data-act="srv" data-op="test" data-id="${esc(s.id)}">Testar</button>
        ${s.can_start ? (s.up
          ? `<button type="button" class="botao mini" data-act="srv" data-op="stop" data-id="${esc(s.id)}" ${ocupado ? "disabled" : ""} title="Desliga o servidor e libera a GPU daquela máquina">Desligar</button>`
          : `<button type="button" class="botao mini primario" data-act="srv" data-op="start" data-id="${esc(s.id)}" ${ocupado ? "disabled" : ""} title="Liga por SSH e espera responder">Ligar</button>`) : ""}
        <button type="button" class="botao mini" data-act="srv-editar" data-id="${esc(s.id)}">Editar</button>
        ${s.id === "local" ? "" : `<button type="button" class="botao mini" data-act="srv" data-op="delete" data-id="${esc(s.id)}">Remover</button>`}
      </td></tr>`;
  }).join("");
  const ed = S.servEdit || {};
  const r = ed.remote || {};
  $("#servidores-corpo").innerHTML = `
    ${msg ? `<div class="${msg.ok === false ? "erro" : "alerta"}">${esc(msg.text)}</div>` : ""}
    ${v.fixed_url ? `<div class="alerta">O estúdio foi aberto com --servidor ${esc(v.fixed_url)}: para trocar, abra sem ele.</div>` : ""}
    <table class="tons servidores"><tr><th>Servidor</th><th>Endereço</th><th>Estado</th><th></th></tr>${linhas}</table>
    <h4>${ed.id ? `Editar “${esc(ed.name || ed.id)}”` : "Cadastrar um servidor"}</h4>
    <div class="duas">
      <label class="campo"><span>Id (minúsculas, sem espaço)</span><input type="text" id="srv-id" value="${esc(ed.id || "")}" ${ed.id ? "readonly" : ""} placeholder="ex.: laptop"></label>
      <label class="campo"><span>Nome</span><input type="text" id="srv-nome" value="${esc(ed.name || "")}" placeholder="ex.: Laptop"></label>
    </div>
    <div class="duas">
      <label class="campo"><span>Host SSH (do ~/.ssh/config; o endereço sai dele)</span><input type="text" id="srv-ssh" value="${esc(ed.ssh || "")}" placeholder="ex.: laptop"></label>
      <label class="campo"><span>…ou endereço fixo</span><input type="text" id="srv-url" value="${esc(ed.url || "")}" placeholder="http://192.168.0.16:8766"></label>
    </div>
    <div class="duas">
      <label class="campo"><span>Porta (com host SSH)</span><input type="number" id="srv-porta" value="${esc(ed.port || 8766)}" min="1" max="65535"></label>
      <label class="campo"><span>Pasta do projeto naquela máquina (para ligar por SSH)</span><input type="text" id="srv-dir" value="${esc(r.dir || "")}" placeholder="C:\\sp\\voices\\f1-gatcha"></label>
    </div>
    <div class="duas">
      <label class="campo"><span>Python com torch e qwen-tts naquela máquina</span><input type="text" id="srv-python" value="${esc(r.python || "")}" placeholder="C:\\sp\\voices\\.venv\\Scripts\\python.exe"></label>
      <label class="campo"><span>Pasta dos modelos Qwen3-TTS</span><input type="text" id="srv-modelos" value="${esc(r.models || "")}" placeholder="C:\\sp\\voices\\models"></label>
    </div>
    <div class="duas">
      <label class="campo"><span>Cache do Hugging Face (opcional)</span><input type="text" id="srv-cache" value="${esc(r.cache || "")}"></label>
      <label class="campo"><span>Log do servidor (opcional)</span><input type="text" id="srv-log" value="${esc(r.log || "")}"></label>
    </div>
    <div class="acoes"><button type="button" class="botao primario" data-act="srv-salvar">${ed.id ? "Salvar" : "Cadastrar"}</button>
      ${ed.id ? `<button type="button" class="botao" data-act="srv-novo">Novo cadastro</button>` : ""}
      <span class="nota">Cadastro em <code>${esc(v.config)}</code> (fora do git). Sem a pasta e o Python, o servidor só é usado, não ligado daqui.</span></div>`;
  if (!dlg.open) dlg.showModal();
  clearTimeout(servTimer);
  const andando = v.servers.some((s) => s.op && (s.op.state === "ligando" || s.op.state === "desligando"));
  servTimer = setTimeout(() => { if (dlg.open && !dlg.contains(document.activeElement)) desenharServidores(); else if (dlg.open) servTimer = setTimeout(() => desenharServidores(), 3000); }, andando ? 2000 : 8000);
}

Object.assign(ACOES, {
  servidores() { S.servEdit = null; return desenharServidores(); },
  async srv(el) {
    const op = el.dataset.op;
    if (op === "delete") {
      if (!confirm(`Remover o cadastro “${el.dataset.id}”?`)) return;
    }
    el.disabled = true;
    try {
      const r = await api("POST", "/api/voice-servers", { action: op, id: el.dataset.id });
      await desenharServidores({ ok: r.ok, text: r.message });
      atualizar();
    } catch (err) {
      await desenharServidores({ ok: false, text: err.message });
    }
  },
  "srv-editar"(el) {
    S.servEdit = (S.servidores.servers.find((s) => s.id === el.dataset.id)) || null;
    return desenharServidores();
  },
  "srv-novo"() { S.servEdit = null; return desenharServidores(); },
  async "srv-salvar"() {
    const val = (id) => ($("#" + id).value || "").trim();
    const remote = { dir: val("srv-dir"), python: val("srv-python"), models: val("srv-modelos"), cache: val("srv-cache"), log: val("srv-log") };
    const entry = { id: val("srv-id"), name: val("srv-nome"), ssh: val("srv-ssh"), url: val("srv-url"), port: Number(val("srv-porta") || 8766) };
    if (remote.dir || remote.python) entry.remote = remote;
    try {
      const r = await api("POST", "/api/voice-servers", { action: "save", entry });
      S.servEdit = null;
      await desenharServidores({ ok: true, text: r.message });
    } catch (err) {
      await desenharServidores({ ok: false, text: err.message });
    }
  },
});

document.addEventListener("click", async (ev) => {
  const el = ev.target.closest("[data-act]");
  if (!el || el.disabled) return;
  const acao = ACOES[el.dataset.act];
  if (!acao) return;
  try { await acao(el); } catch (err) { aviso(err.message); }
});
document.addEventListener("change", (ev) => {
  const el = ev.target;
  if ($("#detalhe").contains(el) && (el.dataset.campo || el.dataset.fala)) salvarCampo(el);
});
document.addEventListener("focusout", () => {
  // o redesenho que esperava o usuário sair do campo
  setTimeout(() => { if (S.pending && !digitando()) desenharDetalhe(); }, 150);
});

atualizar();
setInterval(atualizar, 2500);
