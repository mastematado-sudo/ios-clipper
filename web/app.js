(() => {
  const $ = (s) => document.querySelector(s);
  const $$ = (s) => Array.from(document.querySelectorAll(s));

  const state = {
    games: [
      { id: "ffmax", name: "Free Fire MAX", res: "1080p", fps: 60, boost: "equilibrado", dur: 30, stretched: false, mic: false },
      { id: "ff", name: "Free Fire", res: "720p", fps: 60, boost: "turbo", dur: 30, stretched: false, mic: false },
      { id: "codm", name: "COD Mobile", res: "1080p", fps: 60, boost: "equilibrado", dur: 45, stretched: false, mic: true },
      { id: "so2", name: "Standoff 2", res: "1080p", fps: 120, boost: "turbo", dur: 30, stretched: true, mic: false },
    ],
    activeGameId: "ffmax",
    bufferActive: true,
    bufferProgress: 0,
    duration: 30,
    audioGame: true,
    audioMic: false,
    hudVisible: true,
    hudSnap: true,
    hudHideInClip: true,
    hudShowStats: true,
    dnd: false,
    brightHigh: false,
    mergeQueue: [],
    clips: JSON.parse(localStorage.getItem("clipzone_clips") || "[]"),
    protectedApps: [
      { id: "wa", name: "WhatsApp", desc: "Manter notificações/áudio", on: true },
      { id: "sp", name: "Spotify", desc: "Não cortar música de fundo", on: true },
      { id: "dc", name: "Discord", desc: "Proteger call durante o jogo", on: false },
    ],
  };

  function toast(msg) {
    const t = $("#toast");
    t.textContent = msg;
    t.classList.add("show");
    clearTimeout(toast._t);
    toast._t = setTimeout(() => t.classList.remove("show"), 2200);
  }

  function activeGame() {
    return state.games.find((g) => g.id === state.activeGameId) || state.games[0];
  }

  // Navegação
  $$(".nav").forEach((btn) => {
    btn.addEventListener("click", () => {
      $$(".nav").forEach((b) => b.classList.remove("active"));
      $$(".tab-panel").forEach((p) => p.classList.remove("active"));
      btn.classList.add("active");
      $("#" + btn.dataset.tab).classList.add("active");
      $("#hud-drawer").classList.add("hidden");
    });
  });

  // Render Jogos & Perfis
  function renderGames() {
    $("#games-list").innerHTML = state.games
      .map(
        (g) => `
      <div class="game-row ${g.id === state.activeGameId ? "active" : ""}" data-id="${g.id}">
        <div>
          <strong>${g.name}</strong>
          <span>${g.res} • ${g.fps} FPS • ${g.dur}s • Booster ${g.boost}${g.stretched ? " • Esticada" : ""}</span>
        </div>
        <span class="badge-cyan">${g.id === state.activeGameId ? "Ativo" : "Selecionar"}</span>
      </div>`
      )
      .join("");
    $$(".game-row").forEach((row) => {
      row.addEventListener("click", () => {
        state.activeGameId = row.dataset.id;
        syncProfileForm();
        renderGames();
      });
    });
  }

  function syncProfileForm() {
    const g = activeGame();
    $("#profile-title").textContent = `Perfil: ${g.name}`;
    $("#gp-res").value = g.res;
    $("#gp-fps").value = String(g.fps);
    $("#gp-boost").value = g.boost;
    $("#gp-dur").value = String(g.dur);
    $("#gp-stretched").checked = g.stretched;
    $("#gp-mic").checked = g.mic;
    state.duration = g.dur;
    state.audioMic = g.mic;
    $("#aud-mic").checked = g.mic;
    $("#ed-stretch").checked = g.stretched;
    updateEditorPreview();
    updateClipUI();
  }

  ["#gp-res", "#gp-fps", "#gp-boost", "#gp-dur", "#gp-stretched", "#gp-mic"].forEach((sel) => {
    $(sel).addEventListener("change", () => {
      const g = activeGame();
      g.res = $("#gp-res").value;
      g.fps = Number($("#gp-fps").value);
      g.boost = $("#gp-boost").value;
      g.dur = Number($("#gp-dur").value);
      g.stretched = $("#gp-stretched").checked;
      g.mic = $("#gp-mic").checked;
      state.duration = g.dur;
      state.audioMic = g.mic;
      $("#aud-mic").checked = g.mic;
      $("#ed-stretch").checked = g.stretched;
      renderGames();
      updateEditorPreview();
      updateClipUI();
    });
  });

  $("#btn-add-game").addEventListener("click", () => {
    const name = prompt("Nome do jogo para criar perfil:");
    if (!name || !name.trim()) return;
    const id = "g_" + Date.now();
    state.games.push({ id, name: name.trim(), res: "1080p", fps: 60, boost: "equilibrado", dur: 30, stretched: false, mic: false });
    state.activeGameId = id;
    renderGames();
    syncProfileForm();
    toast(`Perfil criado para ${name.trim()}!`);
  });

  $("#btn-launch-profile").addEventListener("click", () => {
    const g = activeGame();
    toast(`✓ Perfil ${g.name} armado (${g.res} ${g.fps}fps • ${g.dur}s)!`);
  });

  // Presets de criadores
  const creatorPresets = {
    comp: { res: "1080p", fps: 60, boost: "turbo", dur: 30, stretched: false, mic: false, label: "Preset Competitivo Clean aplicado!" },
    tiktok: { res: "1080p", fps: 60, boost: "equilibrado", dur: 15, stretched: true, mic: false, label: "Preset Highlights 9:16 aplicado!" },
    leve: { res: "720p", fps: 30, boost: "leve", dur: 30, stretched: false, mic: false, label: "Preset Celular Frio aplicado!" },
  };
  $$("#creator-presets button").forEach((btn) => {
    btn.addEventListener("click", () => {
      const p = creatorPresets[btn.dataset.preset];
      const g = activeGame();
      Object.assign(g, { res: p.res, fps: p.fps, boost: p.boost, dur: p.dur, stretched: p.stretched, mic: p.mic });
      syncProfileForm();
      renderGames();
      toast(p.label);
    });
  });

  // Modo Clipe
  function updateClipUI() {
    $("#ring-sec").textContent = `${state.duration}s`;
    $("#hud-bubble-sec").textContent = `${state.duration}s`;
    const artSec = $("#panel-art-sec");
    if (artSec) artSec.textContent = `${state.duration}s`;
    $("#dur-label").textContent = `${state.duration} seg`;
    $("#dur-slider").value = state.duration;
    $("#ed-trim").max = state.duration;
    $("#ed-trim").value = Math.min(Number($("#ed-trim").value), state.duration);
    $("#ed-trim-label").textContent = `0s → ${$("#ed-trim").value}s`;
    $("#clip-hero-title").textContent = state.bufferActive ? `Buffer de ${state.duration}s armado` : "Buffer pausado";
    $$("#dur-pills button").forEach((b) => b.classList.toggle("active", Number(b.dataset.sec) === state.duration));
    const pct = Math.min(100, Math.max(10, (state.bufferProgress / state.duration) * 100));
    $("#clip-ring").style.strokeDashoffset = state.bufferActive ? 213.6 - (213.6 * pct) / 100 : 213.6;
  }

  setInterval(() => {
    if (!state.bufferActive) return;
    state.bufferProgress = Math.min(state.duration, state.bufferProgress + 1);
    updateClipUI();
  }, 1000);

  $$("#dur-pills button").forEach((btn) => {
    btn.addEventListener("click", () => {
      state.duration = Number(btn.dataset.sec);
      activeGame().dur = state.duration;
      renderGames();
      updateClipUI();
    });
  });
  $("#dur-slider").addEventListener("input", (e) => {
    state.duration = Number(e.target.value);
    updateClipUI();
  });
  $("#btn-toggle-buffer").addEventListener("click", () => {
    state.bufferActive = !state.bufferActive;
    updateClipUI();
    toast(state.bufferActive ? "Buffer retroativo ativo" : "Buffer pausado");
  });
  $("#aud-game").addEventListener("change", (e) => { state.audioGame = e.target.checked; });
  $("#aud-mic").addEventListener("change", (e) => {
    state.audioMic = e.target.checked;
    $("#hd-mic").classList.toggle("on", state.audioMic);
  });

  function saveClip() {
    const g = activeGame();
    const now = new Date();
    const clip = {
      id: Date.now(),
      title: `${g.name} ${String(now.getHours()).padStart(2, "0")}:${String(now.getMinutes()).padStart(2, "0")}:${String(now.getSeconds()).padStart(2, "0")}`,
      res: g.res,
      fps: g.fps,
      dur: state.duration,
      audio: state.audioMic ? "Jogo + Mic" : (state.audioGame ? "Só Jogo" : "Mudo"),
      stretched: g.stretched,
    };
    state.clips.unshift(clip);
    localStorage.setItem("clipzone_clips", JSON.stringify(state.clips));
    renderClips();
    toast(`● Últimos ${clip.dur}s salvos (${clip.res} ${clip.fps}fps)!`);
  }
  $("#btn-save-clip").addEventListener("click", saveClip);
  $("#clip-panel-art")?.addEventListener("click", saveClip);

  function renderClips() {
    $("#clips-count").textContent = state.clips.length;
    const list = $("#clips-list");
    if (!state.clips.length) {
      list.innerHTML = '<div class="empty">Nenhum clipe salvo ainda. Toque em "Salvar Clipe" ou na bolha HUD.</div>';
      return;
    }
    list.innerHTML = state.clips
      .map(
        (c) => `
      <div class="clip-row">
        <div>
          <strong>${c.title}</strong>
          <span>${c.dur}s • ${c.res} • ${c.fps}fps • ${c.audio}${c.stretched ? " • Esticada" : ""}</span>
        </div>
        <div class="clip-btns">
          <button class="mini-btn" data-merge="${c.id}">+ Fila</button>
          <button class="mini-btn" data-del="${c.id}">✕</button>
        </div>
      </div>`
      )
      .join("");
    list.querySelectorAll("[data-del]").forEach((b) => {
      b.addEventListener("click", () => {
        state.clips = state.clips.filter((x) => x.id !== Number(b.dataset.del));
        localStorage.setItem("clipzone_clips", JSON.stringify(state.clips));
        renderClips();
      });
    });
    list.querySelectorAll("[data-merge]").forEach((b) => {
      b.addEventListener("click", () => {
        const id = Number(b.dataset.merge);
        if (!state.mergeQueue.includes(id)) state.mergeQueue.push(id);
        $("#merge-count").textContent = state.mergeQueue.length;
        toast(`Adicionado à fila de junção (${state.mergeQueue.length})`);
      });
    });
  }
  $("#btn-clear-clips").addEventListener("click", () => {
    state.clips = [];
    state.mergeQueue = [];
    $("#merge-count").textContent = "0";
    localStorage.setItem("clipzone_clips", "[]");
    renderClips();
  });

  // Editor
  let edRatio = "9-16";
  function updateEditorPreview() {
    const stage = $("#editor-stage");
    stage.className = `editor-stage ratio-${edRatio}`;
    $("#ed-ratio-label").textContent = edRatio.replace("-", ":");
    const bg = $("#ed-sim-bg");
    bg.classList.toggle("stretched", $("#ed-stretch").checked);
    const bri = $("#ed-bri").value;
    const con = $("#ed-con").value;
    bg.style.filter = `brightness(${bri}%) contrast(${con}%)`;
    $("#ed-bri-val").textContent = `${bri}%`;
    $("#ed-con-val").textContent = `${con}%`;
    $("#ed-caption-out").textContent = $("#ed-caption-in").value || "";
    $("#ed-trim-label").textContent = `0s → ${$("#ed-trim").value}s`;
  }
  $$("#ratio-pills button").forEach((btn) => {
    btn.addEventListener("click", () => {
      $$("#ratio-pills button").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      edRatio = btn.dataset.ratio;
      updateEditorPreview();
    });
  });
  ["#ed-stretch", "#ed-caption-in", "#ed-trim", "#ed-bri", "#ed-con"].forEach((s) => {
    $(s).addEventListener("input", updateEditorPreview);
    $(s).addEventListener("change", updateEditorPreview);
  });
  $("#btn-merge-clip").addEventListener("click", () => {
    toast(state.mergeQueue.length > 1 ? `Mesclando ${state.mergeQueue.length} clipes...` : "Adicione 2+ clipes na aba Clipe!");
  });
  $("#btn-export-clip").addEventListener("click", () => {
    toast(`✓ Exportado em ${edRatio.replace("-", ":")}${$("#ed-stretch").checked ? " (Tela Esticada)" : ""}!`);
  });

  // Booster & apps protegidos
  function renderProtected() {
    $("#protected-list").innerHTML = state.protectedApps
      .map(
        (a) => `
      <label class="toggle-item">
        <div><strong>${a.name}</strong><span>${a.desc}</span></div>
        <input type="checkbox" data-app="${a.id}" ${a.on ? "checked" : ""} />
      </label>`
      )
      .join("");
    $("#protected-list").querySelectorAll("input").forEach((el) => {
      el.addEventListener("change", () => {
        const app = state.protectedApps.find((x) => x.id === el.dataset.app);
        if (app) app.on = el.checked;
      });
    });
  }
  $("#btn-run-boost").addEventListener("click", () => {
    $("#m-ram").textContent = "4.1 GB";
    $("#b-ram").textContent = "4.1 GB";
    $("#hd-ram").textContent = "4.1G";
    toast("🚀 Sessão otimizada! Apps protegidos mantidos.");
  });

  // Hz & Ping reais
  function measureHz() {
    let frames = 0;
    const t0 = performance.now();
    function tick(now) {
      frames++;
      if (now - t0 < 700) {
        requestAnimationFrame(tick);
      } else {
        const raw = (frames / (now - t0)) * 1000;
        const hz = raw > 130 ? 144 : raw > 105 ? 120 : raw > 78 ? 90 : 60;
        $("#m-hz").textContent = `${hz}Hz`;
        $("#b-hz").textContent = `${hz} Hz`;
        $("#b-hz-sub").textContent = hz >= 120 ? "ProMotion / Alta" : `Medido: ${Math.round(raw)} Hz`;
        $("#hd-fps").textContent = hz;
      }
    }
    requestAnimationFrame(tick);
  }
  async function testPing() {
    const times = [];
    for (let i = 0; i < 3; i++) {
      const t0 = performance.now();
      try {
        await fetch(`https://www.cloudflare.com/cdn-cgi/trace?t=${Date.now()}-${i}`, { mode: "no-cors", cache: "no-store" });
      } catch {}
      times.push(Math.round(performance.now() - t0));
    }
    const avg = Math.round(times.reduce((a, b) => a + b, 0) / times.length);
    const jitter = Math.max(...times) - Math.min(...times);
    $("#m-ping").textContent = `${avg} ms`;
    $("#b-ping").textContent = `${avg} ms`;
    $("#b-ping-sub").textContent = `Jitter: ${jitter} ms`;
    $("#hd-ping").textContent = `${avg}`;
  }
  $("#btn-measure-hz").addEventListener("click", measureHz);
  $("#btn-test-ping").addEventListener("click", testPing);

  // Bolha Flutuante Arrastável + Mini-painel HUD
  const bubble = $("#hud-bubble");
  const drawer = $("#hud-drawer");
  let drag = false, moved = false, sx = 0, sy = 0, ox = 0, oy = 0;
  bubble.addEventListener("pointerdown", (e) => {
    drag = true; moved = false;
    bubble.setPointerCapture(e.pointerId);
    const r = bubble.getBoundingClientRect();
    sx = e.clientX; sy = e.clientY; ox = r.left; oy = r.top;
    bubble.style.right = "auto"; bubble.style.bottom = "auto";
    bubble.style.left = `${ox}px`; bubble.style.top = `${oy}px`;
  });
  bubble.addEventListener("pointermove", (e) => {
    if (!drag) return;
    const dx = e.clientX - sx, dy = e.clientY - sy;
    if (Math.abs(dx) > 5 || Math.abs(dy) > 5) moved = true;
    bubble.style.left = `${Math.max(6, Math.min(window.innerWidth - bubble.offsetWidth - 6, ox + dx))}px`;
    bubble.style.top = `${Math.max(6, Math.min(window.innerHeight - bubble.offsetHeight - 6, oy + dy))}px`;
  });
  bubble.addEventListener("pointerup", (e) => {
    if (!drag) return;
    drag = false;
    bubble.releasePointerCapture(e.pointerId);
    if (!moved) {
      if (state.hudHideInClip) {
        bubble.style.opacity = "0";
        bubble.style.pointerEvents = "none";
        saveClip();
        toast(`● Últimos ${state.duration}s salvos (painel oculto)!`);
        setTimeout(() => {
          bubble.style.opacity = String(Number($("#hud-op").value) / 100);
          bubble.style.pointerEvents = "auto";
        }, 700);
      } else {
        saveClip();
        bubble.classList.remove("pulse-clip");
        void bubble.offsetWidth;
        bubble.classList.add("pulse-clip");
      }
      drawer.classList.add("hidden");
    } else if (state.hudSnap) {
      const r = bubble.getBoundingClientRect();
      bubble.style.left = `${r.left + r.width / 2 < window.innerWidth / 2 ? 10 : window.innerWidth - r.width - 10}px`;
    }
  });
  $("#btn-toggle-hud").addEventListener("click", () => {
    state.hudVisible = !state.hudVisible;
    bubble.classList.toggle("hidden", !state.hudVisible);
    if (!state.hudVisible) drawer.classList.add("hidden");
  });
  $("#hd-clip").addEventListener("click", () => { saveClip(); drawer.classList.add("hidden"); });
  $("#hd-mic").addEventListener("click", (e) => {
    state.audioMic = !state.audioMic;
    $("#aud-mic").checked = state.audioMic;
    e.currentTarget.classList.toggle("on", state.audioMic);
    toast(state.audioMic ? "Microfone ligado" : "Microfone mutado");
  });
  $("#hd-bright").addEventListener("click", (e) => {
    state.brightHigh = !state.brightHigh;
    e.currentTarget.classList.toggle("on", state.brightHigh);
    toast(state.brightHigh ? "Brilho máximo (simulação)" : "Brilho padrão");
  });
  $("#hd-dnd").addEventListener("click", (e) => {
    state.dnd = !state.dnd;
    e.currentTarget.classList.toggle("on", state.dnd);
    toast(state.dnd ? "Não Perturbe ativado" : "Não Perturbe desativado");
  });

  // Ajustes HUD
  $("#hud-size").addEventListener("input", (e) => {
    const v = Number(e.target.value);
    $("#hud-size-val").textContent = `${v} px`;
    bubble.style.width = `${v}px`;
    bubble.style.height = "auto";
    $("#hud-bubble-sec").style.fontSize = `${Math.max(0.65, (v / 210) * 0.95).toFixed(2)}rem`;
  });
  $("#hud-op").addEventListener("input", (e) => {
    const v = Number(e.target.value);
    $("#hud-op-val").textContent = `${v}%`;
    bubble.style.opacity = v / 100;
  });
  $("#hud-snap").addEventListener("change", (e) => { state.hudSnap = e.target.checked; });
  $("#hud-hide-in-clip").addEventListener("change", (e) => { state.hudHideInClip = e.target.checked; });
  $("#hud-stats").addEventListener("change", (e) => {
    state.hudShowStats = e.target.checked;
    $("#hd-stats").style.display = state.hudShowStats ? "grid" : "none";
  });

  // Aba Imagem: Realce de cor / Capa Vermelho + Qualidade sem lag
  const colorPresets = {
    normal: { sat: 100, bri: 100, con: 100, warm: 0, label: "Normal" },
    capa: { sat: 165, bri: 112, con: 122, warm: 4, label: "Capa Vermelho" },
    cinema: { sat: 130, bri: 104, con: 128, warm: -2, label: "Cinema" },
    noite: { sat: 125, bri: 128, con: 112, warm: 2, label: "Brilho Noite" },
  };
  function updateColorPreview() {
    const sat = $("#cg-sat").value;
    const bri = $("#cg-bri").value;
    const con = $("#cg-con").value;
    const warm = Number($("#cg-warm").value);
    $("#cg-sat-val").textContent = `${sat}%`;
    $("#cg-bri-val").textContent = `${bri}%`;
    $("#cg-con-val").textContent = `${con}%`;
    $("#cg-warm-val").textContent = `${warm >= 0 ? "+" : ""}${warm}`;
    const filter = `saturate(${sat}%) brightness(${bri}%) contrast(${con}%) hue-rotate(${warm}deg)`;
    $("#color-preview-img").style.filter = filter;
  }
  $$("#color-presets button").forEach((btn) => {
    btn.addEventListener("click", () => {
      $$("#color-presets button").forEach((b) => b.classList.remove("active"));
      btn.classList.add("active");
      const p = colorPresets[btn.dataset.cp];
      $("#cg-sat").value = p.sat;
      $("#cg-bri").value = p.bri;
      $("#cg-con").value = p.con;
      $("#cg-warm").value = p.warm;
      $("#color-preset-badge").textContent = p.label;
      updateColorPreview();
    });
  });
  ["#cg-sat", "#cg-bri", "#cg-con", "#cg-warm"].forEach((s) => {
    $(s).addEventListener("input", updateColorPreview);
  });
  $("#btn-apply-color").addEventListener("click", () => {
    $("#ed-bri").value = $("#cg-bri").value;
    $("#ed-con").value = $("#cg-con").value;
    updateEditorPreview();
    toast("✓ Realce aplicado nos clipes e no Editor!");
  });

  // Init
  renderGames();
  syncProfileForm();
  renderClips();
  renderProtected();
  updateColorPreview();
  measureHz();
  testPing();
})();
