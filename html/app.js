// vanta-hud page. The client sends messages only when something changed; this file draws them.
(() => {
    const $ = (s) => document.querySelector(s);
    const hudEl = $('#hud');

    // ── scale: laid out for 1080p, zoomed to the real screen height ──
    function fit() {
        const zoom = window.innerHeight / 1080;
        hudEl.style.zoom = zoom;
        hudEl.style.setProperty('--zoom', zoom);
    }
    window.addEventListener('resize', fit);
    fit();

    const money = (n) => '$' + Math.round(n).toLocaleString('en-US');

    // ── status rings ──
    const RINGS = [
        ['health', 'heart'], ['armor', 'vest'], ['hunger', 'burger'], ['thirst', 'bottle'],
        ['stamina', 'bolt'], ['stress', 'brain'], ['oxygen', 'bubbles'], ['voice', 'mic'],
    ];
    $('#vitals').innerHTML = RINGS.map(([key, ic]) => `
        <div class="v-ring v-ring--${key} is-hidden" id="ring-${key}">
            <svg class="v-ring__track" viewBox="0 0 42 42"><circle class="v-ring__bg" cx="21" cy="21" r="18"/><circle class="v-ring__fill" cx="21" cy="21" r="18"/></svg>
            ${icon(ic)}
        </div>`).join('');

    const clamp = (v) => Math.max(0, Math.min(100, Number(v) || 0));
    function setRing(key, value, { show = true, low = false } = {}) {
        const el = $(`#ring-${key}`);
        el.style.setProperty('--value', clamp(value));
        el.classList.toggle('is-hidden', !show);
        el.classList.toggle('is-low', low);
    }

    function status(s) {
        setRing('health', s.health, { low: s.health <= 25 });
        setRing('armor', s.armor, { show: s.armor > 0 });
        setRing('hunger', s.hunger, { low: s.hunger <= 20 });
        setRing('thirst', s.thirst, { low: s.thirst <= 20 });
        setRing('stamina', s.stamina ?? 100, { low: s.stamina != null && s.stamina <= 20 });
        setRing('stress', s.stress, { show: s.stress > 0 });
        setRing('oxygen', s.oxygen ?? 100, { show: s.oxygen != null, low: s.oxygen != null && s.oxygen <= 25 });
        const voice = s.voice || {};
        setRing('voice', ((voice.range || 2) / 3) * 100);
        const ring = $('#ring-voice');
        ring.classList.toggle('is-talking', !!voice.talking && !voice.radio);
        ring.classList.toggle('is-radio', !!voice.talking && !!voice.radio);
    }

    // ── minimap anchor ──
    function anchor(a) {
        const wrap = $('#vitalsWrap');
        wrap.style.setProperty('--map-left', a.left);
        wrap.style.setProperty('--map-top', a.top);
        wrap.style.setProperty('--map-bottom', a.bottom);
        wrap.classList.toggle('no-map', !a.visible);
    }

    // ── compass ──
    const PX_PER_DEG = 3.2;
    const NAMES = { 0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW' };
    const ORDER = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    let ticks = '';
    for (let d = -360; d <= 720; d += 15) {
        const n = ((d % 360) + 360) % 360;
        ticks += NAMES[n] !== undefined
            ? `<span class="v-compass__tick ${n % 90 === 0 ? 'is-cardinal' : ''}" style="left:${d * PX_PER_DEG}px">${NAMES[n]}</span>`
            : `<span class="v-compass__tick is-minor" style="left:${d * PX_PER_DEG}px"></span>`;
    }
    $('#ticks').innerHTML = ticks;

    function compass(c) {
        if (c.heading != null) {
            const h = ((c.heading % 360) + 360) % 360;
            $('#ticks').style.transform = `translateX(${-h * PX_PER_DEG}px)`;
            $('#heading').textContent = `${ORDER[Math.round(h / 45) % 8]} ${Math.round(h)}°`;
        }
        if (c.street != null) $('#street').textContent = c.street;
        if (c.zone != null) $('#zone').textContent = c.zone;
    }

    // ── money ──
    function moneyUpdate(m) {
        const delta = m.delta ? `<span class="v-money__delta ${m.minus ? 'is-minus' : 'is-plus'}">${m.minus ? '−' : '+'}${money(m.delta)}</span>` : '';
        const showDelta = m.deltaType;
        $('#money').innerHTML = `
            <div class="v-money__row hud-money__row--cash">${showDelta === 'cash' ? delta : ''}<span class="v-money__label">${icon('cash')}Cash</span><span class="v-money__value">${money(m.cash)}</span></div>
            <div class="v-money__row hud-money__row--bank">${showDelta === 'bank' ? delta : ''}<span class="v-money__label">${icon('card')}Bank</span><span class="v-money__value v-money__value--bank">${money(m.bank)}</span></div>`;
    }

    // ── player ID and job ──
    const esc = (t) => String(t ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
    function identity(p) {
        const el = $('#identity');
        el.classList.toggle('is-hidden', p.id == null);
        const job = p.job ? `${esc(p.job)}${p.grade ? ` · ${esc(p.grade)}` : ''}` : 'Unemployed';
        el.innerHTML = `
            <span class="hud-identity__id">${icon('user')}ID ${esc(p.id)}</span>
            <span class="hud-identity__job ${p.onduty ? 'is-on' : 'is-off'}" title="${p.onduty ? 'On duty' : 'Off duty'}">${job}</span>`;
    }

    // ── vehicle ──
    $('#flagBelt').innerHTML = icon('seatbelt');
    $('#flagCruise').innerHTML = icon('gauge');
    $('#flagEngine').innerHTML = icon('engine');
    $('#fuelLabel').innerHTML = icon('fuel') + 'Fuel';

    function vehicle(v) {
        $('#vehicle').classList.toggle('is-hidden', !v.show);
        if (!v.show) return;
        $('#speed').textContent = Math.round(v.speed || 0);
        if (v.unit) $('#unit').textContent = v.unit;
        const belt = $('#flagBelt');
        belt.style.display = v.beltEnabled === false ? 'none' : '';
        belt.className = 'v-flag ' + (v.belt ? 'is-on' : 'is-warn');
        $('#flagCruise').className = 'v-flag ' + (v.cruise ? 'is-on' : '');
        const eng = $('#flagEngine');
        eng.className = 'v-flag ' + ((v.checkEngine || (v.engine != null && v.engine < 30)) ? 'is-warn' : '');
        // .title is a DOM property, so the fault names need no HTML escaping
        eng.title = v.checkEngine && Array.isArray(v.faults) && v.faults.length ? 'Check engine: ' + v.faults.map(String).join(', ') : 'Engine';
        const fuel = clamp(v.fuel);
        $('#fuelText').textContent = `${Math.round(fuel)}%`;
        $('#fuelMeter').className = 'v-meter' + (fuel < 15 ? ' v-meter--danger' : fuel < 30 ? ' v-meter--warn' : '');
        $('#fuelMeter span').style.width = `${fuel}%`;
    }

    // ── messages from the client ──
    const handlers = {
        visible: (d) => hudEl.classList.toggle('is-hidden', !d.show),
        accent: (d) => d.color && document.documentElement.style.setProperty('--v-accent', d.color),
        status, anchor, compass, vehicle, identity,
        money: moneyUpdate,
    };
    window.addEventListener('message', (e) => {
        const d = e.data;
        if (d && handlers[d.action]) handlers[d.action](d);
    });

    // Outside the game (e.g. opened in a browser), show sample data so the layout can be checked
    if (!window.GetParentResourceName) {
        document.body.style.background = 'linear-gradient(180deg, #0d1020, #1b1413)'; // stand-in for the game world
        handlers.visible({ show: true });
        status({ health: 86, armor: 40, hunger: 64, thirst: 18, stamina: 55, stress: 30, voice: { range: 2, talking: true } });
        anchor({ left: 0.0145, top: 0.795, bottom: 0.968, visible: true });
        compass({ heading: 45, street: 'Vespucci Blvd', zone: 'Little Seoul' });
        moneyUpdate({ cash: 1240, bank: 48210, delta: 250, deltaType: 'cash' });
        identity({ id: 12, job: 'Taxi', grade: 'Driver', onduty: true });
        vehicle({ show: true, speed: 62, unit: 'MPH', fuel: 24, belt: false, cruise: true, engine: 80 });
    }
})();

// Accent colour: in game, ask the resource for Config.UI.Accent from vanta-core
if (typeof window.GetParentResourceName === 'function') {
    fetch('https://' + GetParentResourceName() + '/vantaAccent', { method: 'POST', body: '{}' })
        .then(function (r) { return r.json(); })
        .then(function (d) {
            if (d && typeof d.accent === 'string' && /^#[0-9a-f]{3,8}$/i.test(d.accent)) {
                document.documentElement.style.setProperty('--v-accent', d.accent);
            }
        })
        .catch(function () { /* keep the default accent */ });
}
