(() => {
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // Exact 5x7 dot-matrix glyphs from FastDrop docs/DESIGN.md (slashed zero included)
  const GLYPHS = {
    '0': [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
    '1': [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
    '2': [0b01110, 0b10001, 0b00001, 0b00010, 0b00100, 0b01000, 0b11111],
    '3': [0b11111, 0b00010, 0b00100, 0b00010, 0b00001, 0b10001, 0b01110],
    '4': [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
    '5': [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
    '6': [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
    '7': [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
    '8': [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
    '9': [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
    '-': [0b00000, 0b00000, 0b00000, 0b01110, 0b00000, 0b00000, 0b00000],
    '.': [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00100],
    ' ': [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000],
  };

  const PALETTES = {
    send:    { lit: '#161513', unlit: '#DA4F1D' },
    receive: { lit: '#FFFFFF', unlit: '#4F5AFF' },
    ok:      { lit: '#161513', unlit: '#1E9648' },
    danger:  { lit: '#FFFFFF', unlit: '#DD3E50' },
  };

  function drawMatrix(canvas, text, paletteKey, opts = {}) {
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    const pal = PALETTES[paletteKey] || PALETTES.send;
    const pitch = opts.pitch || 11;
    const radius = opts.radius || 4.1;
    const dotGap = opts.gap || 1.1;

    // Measure total dot columns
    const chars = String(text).split('');
    let totalCols = 0;
    chars.forEach((ch, idx) => {
      totalCols += ch === '.' ? 1 : 5;
      if (idx < chars.length - 1) totalCols += dotGap;
    });

    const logicalW = Math.ceil((totalCols + 1) * pitch);
    const logicalH = Math.ceil(7.6 * pitch);
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    if (canvas.width !== logicalW * dpr || canvas.height !== logicalH * dpr) {
      canvas.width = logicalW * dpr;
      canvas.height = logicalH * dpr;
      canvas.style.width = `${logicalW}px`;
      canvas.style.height = `${logicalH}px`;
    }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, logicalW, logicalH);

    let xCol = 0.5;
    for (const ch of chars) {
      const rows = GLYPHS[ch] || GLYPHS[' '];
      const cols = ch === '.' ? 1 : 5;
      for (let r = 0; r < 7; r++) {
        for (let c = 0; c < cols; c++) {
          const isDot = ch === '.' ? r === 6 : Boolean(rows[r] & (1 << (4 - c)));
          ctx.fillStyle = isDot ? pal.lit : pal.unlit;
          ctx.beginPath();
          ctx.arc((xCol + c + 0.5) * pitch, (r + 0.8) * pitch, radius, 0, Math.PI * 2);
          ctx.fill();
        }
      }
      xCol += cols + dotGap;
    }
    canvas.setAttribute('aria-label', `${text}`);
  }

  // Theme toggle
  const themeBtn = document.getElementById('themeToggle');
  themeBtn?.addEventListener('click', () => {
    const next = document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark';
    document.documentElement.dataset.theme = next;
  });

  // Hero interactive dot-matrix readout
  const heroMatrix = document.getElementById('heroMatrix');
  const heroPanel = document.getElementById('heroReadoutPanel');
  const heroTag = document.getElementById('heroReadoutTag');
  const heroSub = document.getElementById('heroSub');
  const heroModes = {
    send:    { val: '46.2', pal: 'send',    tag: '5 GHz · 4 streams', sub: 'Phone → Mac' },
    receive: { val: '35.1', pal: 'receive', tag: '5 GHz · zero-copy', sub: 'Mac → Phone' },
    done:    { val: '46.2', pal: 'ok',      tag: 'Verified · 0 errors', sub: 'Saved locally' },
  };
  let activeHeroMode = 'send';
  function setHeroMode(mode) {
    activeHeroMode = mode;
    const cfg = heroModes[mode];
    heroPanel.className = `hero-readout-panel state-${mode}`;
    heroTag.textContent = cfg.tag;
    heroSub.textContent = cfg.sub;
    drawMatrix(heroMatrix, cfg.val, cfg.pal, { pitch: 9.8, radius: 3.9, gap: 1.5 });
    document.querySelectorAll('[data-hero-mode]').forEach((b) => {
      b.classList.toggle('active', b.dataset.heroMode === mode);
    });
  }
  setHeroMode('send');
  document.querySelectorAll('[data-hero-mode]').forEach((btn) => {
    btn.addEventListener('click', () => setHeroMode(btn.dataset.heroMode));
  });

  // Slight live shimmer on hero readout (4 Hz EMA feel)
  if (!reducedMotion) {
    const offsets = [0, 0.2, -0.1, 0.1, -0.2, 0];
    let step = 0;
    setInterval(() => {
      if (activeHeroMode === 'done') return;
      const base = activeHeroMode === 'send' ? 46.2 : 35.1;
      const v = (base + offsets[step % offsets.length]).toFixed(1);
      drawMatrix(heroMatrix, v, activeHeroMode, { pitch: 9.8, radius: 3.9, gap: 1.5 });
      step++;
    }, 650);
  }

  // Signal color-key switcher
  const SIGNAL_DATA = {
    send: {
      word: 'Send', hex: '#FF5A1F', fg: '#161513', contrast: 'AA 5.9:1 on #161513',
      title: 'Outgoing transfers and selection',
      desc: 'Marks the Send dock button, selected device ports, multi-send targets, and the dot-matrix panel while bytes leave your device. Orange never identifies a device type so it can never be mistaken for incoming.',
      uses: ['Dock Send button', 'Selected ports', 'Sending panel', 'Waiting for accept code'],
    },
    receive: {
      word: 'Receive', hex: '#2E3BFF', fg: '#FFFFFF', contrast: 'AA 6.6:1 on #FFFFFF',
      title: 'Incoming visibility and Accept',
      desc: 'Used for Receive, Accept, Scan sender’s QR, the incoming transfer panel, and the 4-digit confirmation code shown to the receiver. Phone and Video identity plates share ultramarine.',
      uses: ['Dock Receive button', 'Accept offer', 'Receiving panel', 'Phone & video plates'],
    },
    web: {
      word: 'Browser', hex: '#FFC21A', fg: '#161513', contrast: 'AAA 11.3:1 on #161513',
      title: 'Share with any device (no app)',
      desc: 'Warm yellow marks the temporary browser server flow, TV devices, and photo plates. Scan two QR codes from an iPhone or PC to exchange files straight in Safari or Chrome.',
      uses: ['Web share row', 'Start sharing', 'TV & photo plates', 'Browser client events'],
    },
    text: {
      word: 'Text', hex: '#FF5FA2', fg: '#161513', contrast: 'AA 6.4:1 on #161513',
      title: 'Messages, links, clipboard & music',
      desc: 'Hot pink highlights the Text picker tab, clipboard quick-send accents, Copy / Open link actions on received messages, and music plates. "Things you read or hear" stay grouped together.',
      uses: ['Text tab', 'Clipboard preview', 'Copy & Open link', 'Music plates'],
    },
    ok: {
      word: 'Done', hex: '#1FAE52', fg: '#161513', contrast: 'AA 6.3:1 on #161513',
      title: 'Completed transfers & ready status',
      desc: 'Flashes across the full transfer panel when a transfer finishes cleanly, with average speed on the readout. Also marks the ready LED on Wi-Fi, Install/Open actions, and Laptop/App plates.',
      uses: ['Done panel', 'Ready LED', 'Laptop & app plates', 'QR scan success'],
    },
    danger: {
      word: 'Retry', hex: '#D7192F', fg: '#FFFFFF', contrast: 'AA 5.2:1 on #FFFFFF',
      title: 'Interrupted & destructive states',
      desc: 'Alarm red freezes the last speed on the panel when a link drops—showing that Retry continues from the exact missing chunk. Pushed far from Signal orange so text contrast separates them too.',
      uses: ['Failed panel', 'Connection lost', 'Remove trusted device', 'Stop sharing'],
    },
  };
  document.querySelectorAll('.sig-key').forEach((btn) => {
    btn.addEventListener('click', () => {
      const d = SIGNAL_DATA[btn.dataset.sig];
      if (!d) return;
      document.querySelectorAll('.sig-key').forEach((k) => {
        k.classList.toggle('active', k === btn);
        k.setAttribute('aria-selected', k === btn ? 'true' : 'false');
      });
      const sw = document.getElementById('sigSwatch');
      sw.style.background = d.hex;
      sw.style.color = d.fg;
      document.getElementById('sigWord').textContent = d.word;
      document.getElementById('sigContrast').textContent = d.contrast;
      document.getElementById('sigTitle').textContent = d.title;
      document.getElementById('sigDesc').textContent = d.desc;
      document.getElementById('sigUses').innerHTML = d.uses.map((u) => `<span>${u}</span>`).join('');
    });
  });

  // Connect pairing switcher
  const CONN_DATA = {
    lan: {
      aTitle: 'Sender phone', aSub: '192.168.31.53', aCls: 'plate-phone',
      bTitle: 'MacBook / TV / Phone', bSub: '192.168.31.20', bCls: 'plate-mac',
      badge: 'UDP 53531 → TCP 53530',
      desc: 'Devices announce themselves over local multicast and broadcast. If a router drops discovery packets, FastDrop falls back to a fast subnet scan or manual IP.',
    },
    direct: {
      aTitle: 'Sender phone', aSub: 'Wi-Fi Direct client', aCls: 'plate-phone',
      bTitle: 'Receiver phone', bSub: '5 GHz Direct group', bCls: 'plate-phone',
      badge: 'Zero router · Direct link',
      desc: 'No Wi-Fi network at all? FastDrop creates a Wi-Fi Direct group (preferring 5 GHz matched to the active channel) so the radio does not hop frequencies mid-transfer.',
    },
    tv: {
      aTitle: 'Living room TV', aSub: 'Show my QR', aCls: 'plate-tv',
      bTitle: 'Phone (camera)', bSub: 'Scan sender QR', bCls: 'plate-phone',
      badge: 'QR pairing · No camera on TV',
      desc: 'On Android TVs without a camera, choose Send → Show my QR. Your phone scans it from Receive → Scan sender’s QR, joins the link, and receives cleanly.',
    },
    browser: {
      aTitle: 'Android phone', aSub: 'Built-in HTTP server', aCls: 'plate-phone',
      bTitle: 'iPhone / PC browser', bSub: 'Safari / Chrome', bCls: 'plate-web',
      badge: 'QR 1 Wi-Fi · QR 2 URL',
      desc: 'Share with someone who does not have FastDrop installed. First QR joins the hotspot, second QR opens a clean local web page for uploads and downloads.',
    },
  };
  document.querySelectorAll('.connect-tab').forEach((tab) => {
    tab.addEventListener('click', () => {
      const c = CONN_DATA[tab.dataset.conn];
      if (!c) return;
      document.querySelectorAll('.connect-tab').forEach((t) => {
        t.classList.toggle('active', t === tab);
        t.setAttribute('aria-selected', t === tab ? 'true' : 'false');
      });
      document.getElementById('topoATitle').textContent = c.aTitle;
      document.getElementById('topoASub').textContent = c.aSub;
      document.getElementById('topoAPlate').className = `plate ${c.aCls}`;
      document.getElementById('topoBTitle').textContent = c.bTitle;
      document.getElementById('topoBSub').textContent = c.bSub;
      document.getElementById('topoBPlate').className = `plate ${c.bCls}`;
      document.getElementById('topoBadge').textContent = c.badge;
      document.getElementById('topoDesc').textContent = c.desc;
    });
  });

  // 4-digit confirmation code dot-matrix
  const codeMatrix = document.getElementById('codeMatrix');
  function renderCode(code) {
    drawMatrix(codeMatrix, code, 'receive', { pitch: 7.4, radius: 2.8, gap: 1.0 });
  }
  renderCode('4827');
  document.getElementById('regenCodeBtn')?.addEventListener('click', () => {
    const code = String(Math.floor(1000 + Math.random() * 9000));
    renderCode(code);
  });

  // Platform tabs
  document.querySelectorAll('.plat-tab').forEach((tab) => {
    tab.addEventListener('click', () => {
      const id = tab.dataset.plat;
      document.querySelectorAll('.plat-tab').forEach((t) => {
        t.classList.toggle('active', t === tab);
        t.setAttribute('aria-selected', t === tab ? 'true' : 'false');
      });
      document.querySelectorAll('.plat-pane').forEach((p) => {
        p.classList.toggle('active', p.dataset.pane === id);
      });
    });
  });

  // Copy buttons
  document.querySelectorAll('.copy-btn').forEach((btn) => {
    btn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(btn.dataset.copy || '');
        const prev = btn.textContent;
        btn.textContent = 'Copied';
        setTimeout(() => { btn.textContent = prev; }, 1400);
      } catch {
        btn.textContent = 'Select text';
      }
    });
  });

  // Pinned Scroll Transfer Choreography
  const transferChapter = document.getElementById('transfer');
  const scrollPanel = document.getElementById('scrollPanel');
  const scrollMatrix = document.getElementById('scrollMatrix');
  const tpStatus = document.getElementById('tpStatus');
  const tpPercent = document.getElementById('tpPercent');
  const tpMeta = document.getElementById('tpMeta');
  const tpCaption = document.getElementById('tpCaption');
  const tpProgressBar = document.getElementById('tpProgressBar');
  const laneFills = Array.from(document.querySelectorAll('[data-lane]'));
  const laneTxts = Array.from(document.querySelectorAll('[data-lane-txt]'));
  const phasePills = Array.from(document.querySelectorAll('[data-phase]'));

  let lastPhase = -1;
  function applyTransferProgress(p) {
    // p in [0, 1]
    const clamped = Math.max(0, Math.min(1, p));
    let state = 'send';
    let speed = '46.2';
    let pct = 18;
    let status = 'Sending · 4 TCP streams · 53530';
    let caption = 'Plain TCP with large socket buffers keeps weak TV CPUs from stalling behind TLS overhead.';
    let showResume = false;
    let phase = 0;

    if (clamped < 0.34) {
      phase = 0;
      const t = clamped / 0.34;
      pct = Math.round(14 + t * 44);
      speed = (22.4 + t * 23.8).toFixed(1);
      state = 'send';
      status = 'Sending · 4 TCP streams · 53530';
      caption = 'Four parallel streams saturate 5 GHz Wi-Fi. Wi-Fi low-latency and wake locks hold peak radio speed.';
    } else if (clamped < 0.56) {
      phase = 1;
      pct = 63;
      speed = '0.0';
      state = 'danger';
      showResume = true;
      status = 'Connection lost at 63 %';
      caption = 'Receiver keeps verified chunks as a hidden .fdpart file. Nothing already sent is wasted.';
    } else if (clamped < 0.80) {
      phase = 2;
      const t = (clamped - 0.56) / 0.24;
      pct = Math.round(63 + t * 34);
      speed = (38.0 + t * 8.1).toFixed(1);
      state = 'send';
      showResume = true;
      status = 'Resuming missing chunks · 63 % →';
      caption = 'Retry picks up at the exact byte offset where the link dropped—only the missing tail crosses the air.';
    } else {
      phase = 3;
      pct = 100;
      speed = '46.2';
      state = 'ok';
      showResume = false;
      status = 'Done · Saved to ~/Downloads/FastDrop';
      caption = 'All 1.24 GB verified and moved into place atomically. Half-received files are never left behind.';
    }

    scrollPanel.className = `transfer-panel state-${state}${showResume ? ' show-resume' : ''}`;
    tpStatus.textContent = status;
    tpPercent.textContent = `${pct} %`;
    const mb = Math.round((pct / 100) * 1240);
    tpMeta.textContent = `MB/s · ${mb} MB / 1.24 GB`;
    tpCaption.textContent = caption;
    tpProgressBar.style.width = `${pct}%`;

    const offsets = [0, 3, -2, 2];
    laneFills.forEach((fill, idx) => {
      const lp = phase === 3 ? 100 : phase === 1 ? 63 : Math.max(4, Math.min(99, pct + offsets[idx]));
      fill.style.width = `${lp}%`;
      laneTxts[idx].textContent = `${Math.round((lp / 100) * 310)} MB`;
    });

    drawMatrix(scrollMatrix, speed, state, { pitch: 10.8, radius: 4.1, gap: 1.5 });

    if (phase !== lastPhase) {
      lastPhase = phase;
      phasePills.forEach((pill, idx) => pill.classList.toggle('active', idx === phase));
    }
  }

  // Click phase pills to inspect directly
  const phasePositions = [0.22, 0.45, 0.68, 0.92];
  phasePills.forEach((pill, idx) => {
    pill.addEventListener('click', () => {
      applyTransferProgress(phasePositions[idx]);
    });
  });

  // Initial render
  applyTransferProgress(0.18);

  // Scroll ruler + Hero phone tilt + Transfer scrub + Speed bar reveal
  const scrollRuler = document.getElementById('scrollRuler');
  const heroPhone = document.getElementById('heroPhone');
  const speedBarsEl = document.getElementById('speedBars');
  if (speedBarsEl && !reducedMotion && 'IntersectionObserver' in window) {
    const rect = speedBarsEl.getBoundingClientRect();
    if (rect.top > window.innerHeight) {
      speedBarsEl.classList.add('anim-ready');
      const speedObserver = new IntersectionObserver(
        (entries) => {
          entries.forEach((entry) => {
            if (entry.isIntersecting) {
              speedBarsEl.classList.add('is-visible');
              speedObserver.disconnect();
            }
          });
        },
        { threshold: 0.1 }
      );
      speedObserver.observe(speedBarsEl);
    }
  }

  let ticking = false;
  function onScroll() {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(() => {
      const y = window.scrollY;
      const docH = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
      scrollRuler.style.width = `${Math.min(100, (y / docH) * 100)}%`;

      // Subtle hero phone scroll tilt
      if (heroPhone && !reducedMotion && y < 900) {
        const t = y / 900;
        const rotY = -6 + t * 12;
        const rotX = 4 - t * 6;
        const lift = t * -26;
        heroPhone.style.transform = `translate3d(0, ${lift}px, 0) rotateY(${rotY}deg) rotateX(${rotX}deg)`;
      }

      // Scrub pinned transfer sequence on desktop
      if (transferChapter && window.innerWidth > 820) {
        const rect = transferChapter.getBoundingClientRect();
        const scrollable = rect.height - window.innerHeight;
        if (scrollable > 0) {
          const raw = -rect.top / scrollable;
          if (raw >= -0.05 && raw <= 1.05) {
            applyTransferProgress(raw);
          }
        }
      }

      ticking = false;
    });
  }

  window.addEventListener('scroll', onScroll, { passive: true });
  onScroll();
})();
