(() => {
  'use strict';

  /* ================= Helpers ================= */
  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));
  const uid = () => 'p' + Math.random().toString(36).slice(2, 9) + Date.now().toString(36).slice(-4);
  const esc = (s) => String(s == null ? '' : s)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  const debounce = (fn, ms) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };
  const pad2 = (n) => String(n).padStart(2, '0');
  const toISO = (d) => `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;

  function parseISO(iso) {
    if (!iso || typeof iso !== 'string') return null;
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
    if (!m) return null;
    const d = new Date(+m[1], +m[2] - 1, +m[3]);
    return isNaN(d.getTime()) ? null : d;
  }
  function fmtDate(iso) {
    const d = parseISO(iso);
    if (!d) return '';
    return d.toLocaleDateString('fr-FR', { day: 'numeric', month: 'long', year: 'numeric' });
  }
  function yearsText(p) {
    const y1 = p.birth ? p.birth.slice(0, 4) : '';
    const y2 = p.death ? p.death.slice(0, 4) : '';
    if (y1 && y2) return `${y1} – ${y2}`;
    if (y1) return (p.gender === 'F' ? 'Née en ' : 'Né en ') + y1;
    if (y2) return `† ${y2}`;
    return '';
  }
  function ageAt(birthIso, refDate) {
    const b = parseISO(birthIso);
    if (!b || !refDate) return null;
    let a = refDate.getFullYear() - b.getFullYear();
    const m = refDate.getMonth() - b.getMonth();
    if (m < 0 || (m === 0 && refDate.getDate() < b.getDate())) a--;
    return a;
  }
  const fullName = (p) => p ? `${p.first || ''} ${p.last || ''}`.trim() || 'Sans nom' : '';
  const initials = (p) => ((p && p.first ? p.first[0] : '') + (p && p.last ? p.last[0] : '')).toUpperCase() || '?';
  const avatarHTML = (p, cls = 'avatar') => {
    const style = p.gender === 'F' ? '--c1:#8a4b8f;--c2:#c96f3b' : '--c1:#1f5c3a;--c2:#4c8f6a';
    return `<span class="${cls}" style="${style}">${p.photo ? `<img src="${esc(p.photo)}" alt="">` : esc(initials(p))}</span>`;
  };

  /* ================= Storage (IndexedDB) ================= */
  const DB = (() => {
    let dbp = null;
    function open() {
      if (!dbp) dbp = new Promise((resolve, reject) => {
        const req = indexedDB.open('racines-db', 1);
        req.onupgradeneeded = () => req.result.createObjectStore('kv');
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      });
      return dbp;
    }
    async function get(key) {
      const db = await open();
      return new Promise((resolve, reject) => {
        const req = db.transaction('kv').objectStore('kv').get(key);
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      });
    }
    async function set(key, value) {
      const db = await open();
      return new Promise((resolve, reject) => {
        const req = db.transaction('kv', 'readwrite').objectStore('kv').put(value, key);
        req.onsuccess = () => resolve();
        req.onerror = () => reject(req.error);
      });
    }
    return { get, set };
  })();

  /* ================= State ================= */
  let state = { persons: [], unions: [], rootId: null, settings: { familyName: '' } };

  function normalizeState(s) {
    const out = { persons: [], unions: [], rootId: null, settings: { familyName: '' } };
    if (!s || typeof s !== 'object') return out;
    if (Array.isArray(s.persons)) {
      out.persons = s.persons.filter(p => p && p.id).map(p => ({
        id: String(p.id),
        first: String(p.first || ''),
        last: String(p.last || ''),
        gender: ['M', 'F', '?'].includes(p.gender) ? p.gender : '?',
        birth: p.birth || '',
        birthPlace: String(p.birthPlace || ''),
        death: p.death || '',
        deathPlace: String(p.deathPlace || ''),
        bio: String(p.bio || ''),
        photo: p.photo || '',
        audio: p.audio || '',
        parents: Array.isArray(p.parents) ? p.parents.slice(0, 2).map(String) : [],
        spouses: Array.isArray(p.spouses) ? p.spouses.map(String) : [],
        history: Array.isArray(p.history) ? p.history : [],
        createdAt: p.createdAt || Date.now(),
        updatedAt: p.updatedAt || Date.now(),
      }));
    }
    if (Array.isArray(s.unions)) {
      out.unions = s.unions.filter(u => u && u.a && u.b).map(u => ({
        id: String(u.id || 'u' + Math.random().toString(36).slice(2, 9)),
        a: String(u.a), b: String(u.b), date: u.date || '', place: String(u.place || ''),
      }));
    }
    out.rootId = s.rootId ? String(s.rootId) : null;
    if (out.rootId && !out.persons.some(p => p.id === out.rootId)) out.rootId = out.persons[0] ? out.persons[0].id : null;
    if (!out.rootId && out.persons.length) out.rootId = out.persons[0].id;
    if (s.settings && typeof s.settings === 'object') {
      out.settings.familyName = String(s.settings.familyName || '');
    }
    return out;
  }

  let saveTimer = null;
  function scheduleSave() {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => { DB.set('state', state).catch(() => toast('Sauvegarde impossible sur cet appareil.')); }, 250);
  }

  const getPerson = (id) => state.persons.find(p => p.id === id) || null;
  const addHistory = (p, text) => {
    if (!Array.isArray(p.history)) p.history = [];
    p.history.unshift({ t: Date.now(), text });
    if (p.history.length > 60) p.history.length = 60;
  };

  /* ================= Graph ================= */
  function graph() {
    const m = new Map();
    for (const p of state.persons) m.set(p.id, { parents: [], children: [], spouses: [] });
    for (const p of state.persons) {
      const me = m.get(p.id);
      for (const pid of p.parents || []) {
        if (!m.has(pid) || pid === p.id) continue;
        if (!me.parents.includes(pid)) me.parents.push(pid);
        const pr = m.get(pid);
        if (!pr.children.includes(p.id)) pr.children.push(p.id);
      }
      for (const sid of p.spouses || []) {
        if (!m.has(sid) || sid === p.id) continue;
        if (!me.spouses.includes(sid)) me.spouses.push(sid);
        const sp = m.get(sid);
        if (!sp.spouses.includes(p.id)) sp.spouses.push(p.id);
      }
    }
    return m;
  }

  /* ---------- Kinship naming ---------- */
  const spouseWord = (gender) => gender === 'F' ? 'épouse' : 'époux';
  function upLabel(d, gender) {
    if (d === 1) return gender === 'F' ? 'votre mère' : 'votre père';
    const base = gender === 'F' ? 'grand-mère' : 'grand-père';
    return 'votre ' + 'arrière-'.repeat(Math.max(0, d - 2)) + base;
  }
  function downLabel(d, gender) {
    if (d === 1) return gender === 'F' ? 'votre fille' : 'votre fils';
    const base = gender === 'F' ? 'petite-fille' : 'petit-fils';
    return 'votre ' + 'arrière-'.repeat(Math.max(0, d - 2)) + base;
  }
  function uncleLabel(da, gender) { // other is the sibling of an ancestor of root, at distance da from root to common ancestor
    const f = gender === 'F';
    if (da === 2) return f ? 'votre tante' : 'votre oncle';
    const base = f ? 'grand-tante' : 'grand-oncle';
    return 'votre ' + 'arrière-'.repeat(Math.max(0, da - 3)) + base;
  }
  function nephewLabel(db, gender) { // other is a descendant of root's parent, distance db from common ancestor
    const f = gender === 'F';
    if (db === 2) return f ? 'votre nièce' : 'votre neveu';
    const base = f ? 'petite-nièce' : 'petit-neveu';
    return 'votre ' + 'arrière-'.repeat(Math.max(0, db - 3)) + base;
  }
  function cousinLabel(da, db, gender) {
    const deg = Math.min(da, db) - 1;
    const rem = Math.abs(da - db);
    const f = gender === 'F';
    let base;
    if (deg === 1) base = f ? 'cousine' : 'cousin';
    else if (deg === 2) base = f ? 'cousine issue de germain' : 'cousin issu de germain';
    else base = (f ? 'cousine' : 'cousin') + ' au ' + deg + 'e degré';
    if (rem > 0) base += ` (${rem} génération${rem > 1 ? 's' : ''} d'écart)`;
    return 'votre ' + base;
  }

  function ancInfo(id, g) {
    const depth = new Map([[id, 0]]), prev = new Map(), q = [id];
    while (q.length) {
      const cur = q.shift(), d = depth.get(cur);
      for (const par of g.get(cur).parents) {
        if (!depth.has(par)) { depth.set(par, d + 1); prev.set(par, cur); q.push(par); }
      }
    }
    return { depth, prev };
  }
  function descInfo(id, g) {
    const depth = new Map([[id, 0]]), prev = new Map(), q = [id];
    while (q.length) {
      const cur = q.shift(), d = depth.get(cur);
      for (const ch of g.get(cur).children) {
        if (!depth.has(ch)) { depth.set(ch, d + 1); prev.set(ch, cur); q.push(ch); }
      }
    }
    return { depth, prev };
  }
  function chain(info, fromId, toId) {
    const arr = [toId];
    let cur = toId, guard = 0;
    while (cur !== fromId && guard++ < 100) {
      const nx = info.prev.get(cur);
      if (nx == null) break;
      arr.push(nx); cur = nx;
    }
    return arr.reverse();
  }

  function bloodRel(aId, bId) {
    if (aId === bId) return null;
    const g = graph();
    const gB = getPerson(bId) ? getPerson(bId).gender : '?';
    const upA = ancInfo(aId, g);
    if (upA.depth.has(bId)) {
      const d = upA.depth.get(bId);
      return { name: upLabel(d, gB), path: chain(upA, aId, bId) };
    }
    const downA = descInfo(aId, g);
    if (downA.depth.has(bId)) {
      const d = downA.depth.get(bId);
      return { name: downLabel(d, gB), path: chain(downA, aId, bId) };
    }
    const upB = ancInfo(bId, g);
    let best = null;
    for (const [anc, d1] of upA.depth) {
      if (anc === aId || anc === bId || !upB.depth.has(anc)) continue;
      const d2 = upB.depth.get(anc);
      const score = d1 + d2;
      if (!best || score < best.score || (score === best.score && Math.max(d1, d2) < Math.max(best.d1, best.d2))) {
        best = { anc, d1, d2, score };
      }
    }
    if (!best) return null;
    const up = chain(upA, aId, best.anc);
    const down = chain(upB, bId, best.anc).reverse();
    const path = up.concat(down.slice(1));
    const { d1, d2 } = best;
    let name;
    if (d1 === 1 && d2 === 1) {
      const pa = g.get(aId).parents, pb = g.get(bId).parents;
      const shared = pa.filter(x => pb.includes(x));
      // Only call it "half" when both people have two known parents and share just one.
      const half = shared.length === 1 && pa.length > 1 && pb.length > 1;
      name = gB === 'F' ? (half ? 'votre demi-sœur' : 'votre sœur') : (half ? 'votre demi-frère' : 'votre frère');
    } else if (d1 === 1) {
      name = nephewLabel(d2, gB);
    } else if (d2 === 1) {
      name = uncleLabel(d1, gB);
    } else {
      name = cousinLabel(d1, d2, gB);
    }
    return { name, path };
  }

  function relationTo(rootId, otherId) {
    if (!rootId || !otherId) return { name: null, path: [] };
    if (rootId === otherId) return { name: 'vous-même', path: [rootId] };
    const root = getPerson(rootId), other = getPerson(otherId);
    if (!root || !other) return { name: null, path: [] };
    const g = graph();
    const rEdge = g.get(rootId), oEdge = g.get(otherId);
    if (rEdge.spouses.includes(otherId)) {
      return { name: 'votre ' + spouseWord(other.gender), path: [rootId, otherId] };
    }
    const direct = bloodRel(rootId, otherId);
    if (direct) return direct;
    // By marriage: relative of my spouse
    for (const sid of rEdge.spouses) {
      const r = bloodRel(sid, otherId);
      if (r) {
        const sp = getPerson(sid);
        return { name: `${r.name} (du côté de votre ${spouseWord(sp ? sp.gender : '?')})`, path: [rootId].concat(r.path) };
      }
    }
    // By marriage: spouse of my relative
    for (const sid of oEdge.spouses) {
      const r = bloodRel(rootId, sid);
      if (!r) continue;
      const path = r.path.concat([otherId]);
      const fem = other.gender === 'F';
      if (r.name === 'votre père' || r.name === 'votre mère') {
        return { name: fem ? 'votre belle-mère' : 'votre beau-père', path };
      }
      if (r.name === 'votre fils' || r.name === 'votre fille') {
        return { name: fem ? 'votre belle-fille' : 'votre gendre', path };
      }
      if (['votre frère', 'votre demi-frère', 'votre sœur', 'votre demi-sœur'].includes(r.name)) {
        return { name: fem ? 'votre belle-sœur' : 'votre beau-frère', path };
      }
      return { name: `${r.name} par alliance`, path };
    }
    return { name: null, path: [] };
  }

  /* ================= Toast & Modal ================= */
  let toastTimer = null;
  function toast(msg) {
    const el = $('#toast');
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2800);
  }

  let modalState = null;
  let recorder = null;

  function openModal(html, ms) {
    modalState = ms || null;
    $('#modalContent').innerHTML = html;
    $('#modal').hidden = false;
    document.body.style.overflow = 'hidden';
    const card = $('#modalCard');
    if (card) card.scrollTop = 0;
  }
  function closeModal() {
    if ($('#modal').hidden) return;
    $('#modal').hidden = true;
    $('#modalContent').innerHTML = '';
    modalState = null;
    document.body.style.overflow = '';
    if (recorder && recorder.state === 'recording') {
      try { recorder.stop(); } catch (e) { /* ignore */ }
    }
  }

  /* ================= Landing / App ================= */
  function showLanding() {
    $('#landing').hidden = false;
    $('#app').hidden = true;
    document.title = "Racines — L'arbre de votre famille";
  }
  function showApp() {
    $('#landing').hidden = true;
    $('#app').hidden = false;
    renderAll();
  }

  let currentView = 'tree';
  function switchView(view) {
    currentView = view;
    $$('.view').forEach(v => { v.hidden = v.id !== 'view-' + view; });
    $$('[data-view]').forEach(b => b.classList.toggle('is-active', b.dataset.view === view));
    if (view === 'tree') requestAnimationFrame(drawLinks);
    if (view === 'calendar') renderCalendar();
    if (view === 'places') renderPlaces();
  }

  function renderAll() {
    renderTree();
    if (currentView === 'calendar') renderCalendar();
    if (currentView === 'places') renderPlaces();
  }

  /* ================= Onboarding ================= */
  function openOnboarding(prefillLast) {
    const last = prefillLast || state.settings.familyName || '';
    openModal(`
      <p class="m-title">Commençons votre arbre</p>
      <p class="m-sub">Commencez par vous-même. Vous ajouterez les autres ensuite, une personne à la fois.</p>
      <form id="onboardForm" class="form-grid" autocomplete="off">
        <div class="field">
          <label for="ob-first">Prénom *</label>
          <input id="ob-first" name="first" required maxlength="40" placeholder="Ex. : Esther">
        </div>
        <div class="field">
          <label for="ob-last">Nom de famille</label>
          <input id="ob-last" name="last" maxlength="40" value="${esc(last)}" placeholder="Ex. : Ndab">
        </div>
        <div class="field">
          <label for="ob-gender">Genre</label>
          <select id="ob-gender" name="gender">
            <option value="?">Non précisé</option>
            <option value="F">Femme</option>
            <option value="M">Homme</option>
          </select>
        </div>
        <div class="field">
          <label for="ob-birth">Date de naissance</label>
          <input id="ob-birth" name="birth" type="date">
        </div>
        <div class="field full">
          <label for="ob-place">Lieu de naissance</label>
          <input id="ob-place" name="birthPlace" maxlength="80" placeholder="Village, ville, pays">
        </div>
        <div class="form-actions full" style="grid-column:1/-1">
          <button type="button" class="btn btn-ghost" data-close-modal>Annuler</button>
          <button type="submit" class="btn btn-primary">Planter mon arbre 🌱</button>
        </div>
      </form>
    `, { type: 'onboard' });
    const form = $('#onboardForm');
    form.addEventListener('submit', (e) => {
      e.preventDefault();
      const fd = new FormData(form);
      const first = String(fd.get('first') || '').trim();
      if (!first) { toast('Indiquez au moins un prénom.'); return; }
      const p = newPerson({
        first,
        last: String(fd.get('last') || '').trim(),
        gender: String(fd.get('gender') || '?'),
        birth: String(fd.get('birth') || ''),
        birthPlace: String(fd.get('birthPlace') || '').trim(),
      });
      p.history.unshift({ t: Date.now(), text: 'Fiche créée' });
      state.persons.push(p);
      state.rootId = p.id;
      state.settings.familyName = p.last || state.settings.familyName;
      DB.set('state', state);
      closeModal();
      showApp();
      switchView('tree');
      toast(`Bienvenue ${p.first} ! Ajoutez vos parents pour développer l'arbre.`);
    });
  }

  function newPerson(data) {
    return Object.assign({
      id: uid(), first: '', last: '', gender: '?', birth: '', birthPlace: '',
      death: '', deathPlace: '', bio: '', photo: '', audio: '',
      parents: [], spouses: [], history: [], createdAt: Date.now(), updatedAt: Date.now(),
    }, data);
  }

  /* ================= Person form ================= */
  const FIELD_LABELS = {
    first: 'Prénom', last: 'Nom', gender: 'Genre', birth: 'Date de naissance',
    birthPlace: 'Lieu de naissance', death: 'Date de décès', deathPlace: 'Lieu de décès', bio: 'Histoire',
  };

  function openPersonForm(opts) {
    opts = opts || {};
    const editing = opts.id ? getPerson(opts.id) : null;
    const rel = opts.relation || null;
    const target = rel ? getPerson(rel.targetId) : null;
    const p = editing || newPerson({ last: (opts.prefill && opts.prefill.last) || '' });

    let title = 'Ajouter une personne';
    let sub = 'Renseignez ce que vous savez. Le reste peut attendre.';
    if (editing) { title = 'Modifier la fiche'; sub = fullName(editing); }
    else if (rel && target) {
      if (rel.type === 'parent') {
        const nb = (target.parents || []).filter(id => getPerson(id)).length;
        if (nb >= 2) { toast('Deux parents sont déjà enregistrés pour cette personne.'); return; }
        title = 'Ajouter un parent'; sub = `Parent de ${fullName(target)}`;
      } else if (rel.type === 'spouse') { title = 'Ajouter un conjoint'; sub = `Conjoint(e) de ${fullName(target)}`; }
      else if (rel.type === 'child') { title = 'Ajouter un enfant'; sub = `Enfant de ${fullName(target)}`; }
    }

    openModal(`
      <p class="m-title">${esc(title)}</p>
      <p class="m-sub">${esc(sub)}</p>
      <form id="personForm" class="form-grid" autocomplete="off">
        <div class="field">
          <label for="pf-first">Prénom *</label>
          <input id="pf-first" name="first" required maxlength="40" value="${esc(p.first)}">
        </div>
        <div class="field">
          <label for="pf-last">Nom de famille</label>
          <input id="pf-last" name="last" maxlength="40" value="${esc(p.last)}">
        </div>
        <div class="field">
          <label for="pf-gender">Genre</label>
          <select id="pf-gender" name="gender">
            <option value="?"${p.gender === '?' ? ' selected' : ''}>Non précisé</option>
            <option value="F"${p.gender === 'F' ? ' selected' : ''}>Femme</option>
            <option value="M"${p.gender === 'M' ? ' selected' : ''}>Homme</option>
          </select>
        </div>
        <div class="field">
          <label for="pf-birth">Date de naissance</label>
          <input id="pf-birth" name="birth" type="date" value="${esc(p.birth)}">
        </div>
        <div class="field">
          <label for="pf-birthPlace">Lieu de naissance</label>
          <input id="pf-birthPlace" name="birthPlace" maxlength="80" value="${esc(p.birthPlace)}" placeholder="Village, ville, pays">
        </div>
        <div class="field">
          <label for="pf-death">Date de décès</label>
          <input id="pf-death" name="death" type="date" value="${esc(p.death)}">
        </div>
        <div class="field">
          <label for="pf-deathPlace">Lieu de décès</label>
          <input id="pf-deathPlace" name="deathPlace" maxlength="80" value="${esc(p.deathPlace)}">
        </div>
        <div class="field full">
          <label for="pf-bio">Histoire, souvenirs, métier…</label>
          <textarea id="pf-bio" name="bio" maxlength="2000" placeholder="Ce que vous voulez transmettre sur cette personne.">${esc(p.bio)}</textarea>
        </div>
        ${rel && rel.type === 'spouse' ? `
        <div class="field">
          <label for="pf-mdate">Date de mariage</label>
          <input id="pf-mdate" name="mdate" type="date">
        </div>
        <div class="field">
          <label for="pf-mplace">Lieu du mariage</label>
          <input id="pf-mplace" name="mplace" maxlength="80" placeholder="Ville, village">
        </div>` : ''}
        <div class="form-actions" style="grid-column:1/-1">
          <button type="button" class="btn btn-ghost" data-close-modal>Annuler</button>
          <button type="submit" class="btn btn-primary">${editing ? 'Enregistrer' : 'Ajouter à l\'arbre'}</button>
        </div>
      </form>
    `, { type: 'form', id: editing ? editing.id : null });

    const form = $('#personForm');
    form.addEventListener('submit', (e) => {
      e.preventDefault();
      const fd = new FormData(form);
      const data = {
        first: String(fd.get('first') || '').trim(),
        last: String(fd.get('last') || '').trim(),
        gender: String(fd.get('gender') || '?'),
        birth: String(fd.get('birth') || ''),
        birthPlace: String(fd.get('birthPlace') || '').trim(),
        death: String(fd.get('death') || ''),
        deathPlace: String(fd.get('deathPlace') || '').trim(),
        bio: String(fd.get('bio') || '').trim(),
      };
      if (!data.first) { toast('Indiquez au moins un prénom.'); return; }
      if (data.birth && data.death && data.death < data.birth) { toast('La date de décès est avant la naissance.'); return; }

      if (editing) {
        const changes = [];
        for (const k of Object.keys(FIELD_LABELS)) {
          if ((editing[k] || '') !== data[k]) changes.push(FIELD_LABELS[k]);
        }
        const before = JSON.stringify({ ...editing, history: [] });
        Object.assign(editing, data, { updatedAt: Date.now() });
        if (JSON.stringify({ ...editing, history: [] }) !== before) {
          addHistory(editing, changes.length ? 'Modifié : ' + changes.join(', ') : 'Fiche mise à jour');
        }
        scheduleSave();
        closeModal();
        renderAll();
        toast('Fiche enregistrée.');
        return;
      }

      const np = newPerson(data);
      np.history.unshift({ t: Date.now(), text: 'Fiche créée' });
      state.persons.push(np);
      if (!state.rootId) state.rootId = np.id;
      let log = 'Fiche créée';
      if (rel && target) {
        if (rel.type === 'parent') {
          if (!target.parents.includes(np.id)) target.parents.push(np.id);
          log = `Ajouté comme parent de ${fullName(target)}`;
          target.updatedAt = Date.now();
          addHistory(target, `${fullName(np)} ajouté(e) comme parent`);
        } else if (rel.type === 'child') {
          np.parents.push(target.id);
          const spouseId = (target.spouses || []).find(id => getPerson(id));
          if (spouseId && np.parents.length < 2) np.parents.push(spouseId);
          target.updatedAt = Date.now();
          addHistory(target, `${fullName(np)} ajouté(e) comme enfant`);
        } else if (rel.type === 'spouse') {
          if (!target.spouses.includes(np.id)) target.spouses.push(np.id);
          np.spouses.push(target.id);
          target.updatedAt = Date.now();
          addHistory(target, `${fullName(np)} ajouté(e) comme conjoint(e)`);
          const mdate = String(fd.get('mdate') || '');
          const mplace = String(fd.get('mplace') || '').trim();
          if (mdate || mplace) {
            state.unions.push({ id: 'u' + Math.random().toString(36).slice(2, 9), a: target.id, b: np.id, date: mdate, place: mplace });
            log = `Conjoint(e) de ${fullName(target)}, mariage enregistré`;
          }
        }
      }
      np.history.unshift({ t: Date.now(), text: log });
      if (!state.settings.familyName && np.last) state.settings.familyName = np.last;
      scheduleSave();
      closeModal();
      renderAll();
      toast(`${fullName(np)} a rejoint l'arbre.`);
    });
  }

  function deletePerson(id) {
    const p = getPerson(id);
    if (!p) return;
    if (!confirm(`Supprimer définitivement ${fullName(p)} et ses souvenirs (photo, voix) ?`)) return;
    state.persons = state.persons.filter(x => x.id !== id);
    for (const x of state.persons) {
      if (x.parents.includes(id)) { x.parents = x.parents.filter(pid => pid !== id); x.updatedAt = Date.now(); addHistory(x, `${fullName(p)} retiré(e) des parents`); }
      if (x.spouses.includes(id)) { x.spouses = x.spouses.filter(sid => sid !== id); x.updatedAt = Date.now(); addHistory(x, `${fullName(p)} retiré(e) des conjoints`); }
    }
    state.unions = (state.unions || []).filter(u => u.a !== id && u.b !== id);
    if (state.rootId === id) state.rootId = state.persons[0] ? state.persons[0].id : null;
    closeModal();
    if (!state.persons.length) {
      DB.set('state', state);
      showLanding();
      toast('Votre arbre est vide. Commencez quand vous voulez.');
      return;
    }
    scheduleSave();
    renderAll();
    toast(`${fullName(p)} a été retiré(e) de l'arbre.`);
  }

  /* ================= Person detail ================= */
  function relChips(ids, emptyText) {
    const valid = (ids || []).filter(id => getPerson(id));
    if (!valid.length) return `<span class="form-hint">${esc(emptyText || 'Aucun')}</span>`;
    return valid.map(id => {
      const per = getPerson(id);
      return `<button type="button" class="chip-person" data-open-person="${esc(id)}">${avatarHTML(per)}${esc(fullName(per))}</button>`;
    }).join('');
  }

  function openPersonDetail(id) {
    const p = getPerson(id);
    if (!p) return;
    const g = graph().get(id) || { parents: [], children: [], spouses: [] };
    const isRoot = id === state.rootId;
    const age = p.birth ? ageAt(p.birth, p.death ? parseISO(p.death) : new Date()) : null;
    const facts = [];
    if (p.birth || p.birthPlace) facts.push(['Naissance', [fmtDate(p.birth), p.birthPlace].filter(Boolean).join(' · ')]);
    if (p.death || p.deathPlace) facts.push(['Décès', [fmtDate(p.death), p.deathPlace].filter(Boolean).join(' · ')]);
    if (age != null && age >= 0) facts.push([p.death ? 'Âge au décès' : 'Âge', `${age} an${age > 1 ? 's' : ''}`]);
    if (p.gender === 'F' || p.gender === 'M') facts.push(['Genre', p.gender === 'F' ? 'Femme' : 'Homme']);

    const history = (p.history || []).map(h =>
      `<li><span>${esc(h.text)}</span><time>${new Date(h.t).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short', year: 'numeric' })}</time></li>`
    ).join('');

    openModal(`
      <div class="d-hero">
        ${avatarHTML(p)}
        <div>
          ${isRoot ? '<span class="pc-badge" style="position:static;display:inline-block;margin-bottom:.3rem">Vous</span>' : ''}
          <p class="d-name">${esc(fullName(p))}</p>
          <p class="d-life">${esc(yearsText(p) || 'Dates inconnues')}${p.birthPlace ? ' · ' + esc(p.birthPlace) : ''}</p>
        </div>
      </div>
      <div class="d-actions">
        <button type="button" class="btn btn-sm btn-primary" id="btnEdit">✎ Modifier</button>
        <button type="button" class="btn btn-sm btn-ghost" id="btnAddParent">＋ Parent</button>
        <button type="button" class="btn btn-sm btn-ghost" id="btnAddSpouse">＋ Conjoint(e)</button>
        <button type="button" class="btn btn-sm btn-ghost" id="btnAddChild">＋ Enfant</button>
        ${!isRoot ? '<button type="button" class="btn btn-sm btn-ghost" id="btnRel">🔗 Lien avec moi</button>' : ''}
        <button type="button" class="btn btn-sm btn-danger" id="btnDelete">Supprimer</button>
      </div>

      ${facts.length ? `<div class="d-section"><h4>Repères</h4><dl class="d-facts">${facts.map(([k, v]) => `<div class="d-fact"><dt>${esc(k)}</dt><dd>${esc(v)}</dd></div>`).join('')}</dl></div>` : ''}

      ${p.bio ? `<div class="d-section"><h4>Histoire</h4><p class="d-bio">${esc(p.bio)}</p></div>` : ''}

      <div class="d-section">
        <h4>Photo & voix</h4>
        <div class="media-row">
          <div class="media-photo">
            ${p.photo ? `<img src="${esc(p.photo)}" alt="Photo de ${esc(fullName(p))}">` : avatarHTML(p)}
            <div>
              <label class="btn btn-sm btn-ghost" for="photoInput">📷 ${p.photo ? 'Changer la photo' : 'Ajouter une photo'}</label>
              <input id="photoInput" type="file" accept="image/*" hidden>
              ${p.photo ? '<button type="button" class="btn btn-sm btn-ghost" id="btnDelPhoto" style="margin-left:.3rem">Retirer</button>' : ''}
            </div>
          </div>
        </div>
        <div class="audio-box" style="margin-top:.8rem">
          ${p.audio ? `<audio controls preload="metadata" src="${esc(p.audio)}"></audio>` : ''}
          <div class="rec-row">
            <button type="button" class="btn btn-sm ${recorder && recorder.state === 'recording' ? 'btn-danger' : 'btn-terra'}" id="btnRec">${recorder && recorder.state === 'recording' ? '⏹ Arrêter' : (p.audio ? '🎙️ Réenregistrer sa voix' : '🎙️ Enregistrer sa voix')}</button>
            ${p.audio ? '<button type="button" class="btn btn-sm btn-ghost" id="btnDelAudio">Retirer l\'audio</button>' : ''}
            <span class="form-hint" id="recHint">${recorder && recorder.state === 'recording' ? '<span class="rec-dot" style="display:inline-block"></span> Enregistrement en cours…' : 'Un chant, une histoire, une bénédiction : sa voix restera.'}</span>
          </div>
        </div>
      </div>

      <div class="d-section">
        <h4>Famille</h4>
        <div class="rel-list">
          <div class="rel-group"><span class="rel-label">Parents</span>${relChips(g.parents, 'Aucun parent enregistré')}</div>
          <div class="rel-group"><span class="rel-label">Conjoint(e)s</span>${relChips(g.spouses, 'Aucun conjoint enregistré')}</div>
          <div class="rel-group"><span class="rel-label">Enfants</span>${relChips(g.children, 'Aucun enfant enregistré')}</div>
        </div>
      </div>

      ${history ? `<div class="d-section"><h4>Historique de la fiche</h4><ul class="history-list">${history}</ul></div>` : ''}
    `, { type: 'detail', id });

    $('#btnEdit').addEventListener('click', () => openPersonForm({ id }));
    $('#btnAddParent').addEventListener('click', () => openPersonForm({ relation: { type: 'parent', targetId: id } }));
    $('#btnAddSpouse').addEventListener('click', () => openPersonForm({ relation: { type: 'spouse', targetId: id } }));
    $('#btnAddChild').addEventListener('click', () => openPersonForm({ relation: { type: 'child', targetId: id } }));
    const btnRel = $('#btnRel');
    if (btnRel) btnRel.addEventListener('click', () => openRelation(id));
    $('#btnDelete').addEventListener('click', () => deletePerson(id));

    $('#photoInput').addEventListener('change', async (e) => {
      const file = e.target.files && e.target.files[0];
      if (!file) return;
      try {
        const dataUrl = await resizeImage(file, 480);
        p.photo = dataUrl; p.updatedAt = Date.now();
        addHistory(p, 'Photo ajoutée');
        scheduleSave();
        openPersonDetail(id);
        renderAll();
        toast('Photo gardée dans sa fiche.');
      } catch (err) { toast("Impossible de lire cette image."); }
    });
    const btnDelPhoto = $('#btnDelPhoto');
    if (btnDelPhoto) btnDelPhoto.addEventListener('click', () => {
      p.photo = ''; p.updatedAt = Date.now(); addHistory(p, 'Photo retirée');
      scheduleSave(); openPersonDetail(id); renderAll();
    });
    const btnDelAudio = $('#btnDelAudio');
    if (btnDelAudio) btnDelAudio.addEventListener('click', () => {
      p.audio = ''; p.updatedAt = Date.now(); addHistory(p, 'Enregistrement vocal retiré');
      scheduleSave(); openPersonDetail(id);
    });
    $('#btnRec').addEventListener('click', () => toggleRecording(id));
  }

  /* ---------- Photo resize ---------- */
  function resizeImage(file, max) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onerror = () => reject(new Error('read'));
      reader.onload = () => {
        const img = new Image();
        img.onerror = () => reject(new Error('image'));
        img.onload = () => {
          const scale = Math.min(1, max / Math.max(img.width, img.height));
          const w = Math.max(1, Math.round(img.width * scale));
          const h = Math.max(1, Math.round(img.height * scale));
          const c = document.createElement('canvas');
          c.width = w; c.height = h;
          c.getContext('2d').drawImage(img, 0, 0, w, h);
          resolve(c.toDataURL('image/jpeg', 0.82));
        };
        img.src = reader.result;
      };
      reader.readAsDataURL(file);
    });
  }

  /* ---------- Voice recording ---------- */
  function blobToDataURL(blob) {
    return new Promise((resolve, reject) => {
      const r = new FileReader();
      r.onload = () => resolve(r.result);
      r.onerror = () => reject(r.error);
      r.readAsDataURL(blob);
    });
  }

  async function toggleRecording(personId) {
    if (recorder && recorder.state === 'recording') {
      try { recorder.stop(); } catch (e) { /* ignore */ }
      return;
    }
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia || typeof MediaRecorder === 'undefined') {
      toast("L'enregistrement audio n'est pas disponible sur ce navigateur.");
      return;
    }
    let stream;
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: true });
    } catch (err) {
      toast("Micro inaccessible. Autorisez le micro puis réessayez.");
      return;
    }
    const chunks = [];
    let mr;
    try { mr = new MediaRecorder(stream); } catch (err) { stream.getTracks().forEach(t => t.stop()); toast("Enregistrement impossible sur cet appareil."); return; }
    recorder = mr;
    mr.ondataavailable = (e) => { if (e.data && e.data.size) chunks.push(e.data); };
    mr.onstop = async () => {
      stream.getTracks().forEach(t => t.stop());
      recorder = null;
      const p = getPerson(personId);
      if (!p) return;
      try {
        const blob = new Blob(chunks, { type: mr.mimeType || 'audio/webm' });
        if (!blob.size) { toast("Aucun son enregistré."); if (modalState && modalState.type === 'detail' && modalState.id === personId) openPersonDetail(personId); return; }
        const dataUrl = await blobToDataURL(blob);
        p.audio = dataUrl; p.updatedAt = Date.now();
        addHistory(p, 'Enregistrement vocal ajouté');
        scheduleSave();
        renderAll();
        if (!$('#modal').hidden && modalState && modalState.type === 'detail' && modalState.id === personId) openPersonDetail(personId);
        toast('La voix est gardée dans sa fiche.');
      } catch (err) {
        toast("Impossible de sauvegarder l'enregistrement.");
      }
    };
    mr.start();

    const btn = $('#btnRec'), hint = $('#recHint');
    if (btn) { btn.textContent = '⏹ Arrêter'; btn.classList.remove('btn-terra'); btn.classList.add('btn-danger'); }
    if (hint) hint.innerHTML = '<span class="rec-dot" style="display:inline-block"></span> Enregistrement en cours…';
  }

  /* ================= Relation modal ================= */
  function openRelation(presetId) {
    if (!state.rootId || state.persons.length < 2) { toast("Ajoutez au moins une autre personne pour calculer un lien."); return; }
    const root = getPerson(state.rootId);
    const others = state.persons.filter(p => p.id !== state.rootId);
    const sel = presetId && presetId !== state.rootId ? presetId : '';
    openModal(`
      <p class="m-title">Quel lien de parenté ?</p>
      <p class="m-sub">Par rapport à vous, ${esc(fullName(root))}.</p>
      <div class="field">
        <label for="relSelect">Choisissez une personne</label>
        <select id="relSelect">
          <option value="">— Choisir —</option>
          ${others.map(p => `<option value="${esc(p.id)}"${p.id === sel ? ' selected' : ''}>${esc(fullName(p))}${p.birth ? ' (' + p.birth.slice(0, 4) + ')' : ''}</option>`).join('')}
        </select>
      </div>
      <div id="relResult"></div>
    `, { type: 'relation' });
    const select = $('#relSelect');
    const render = () => {
      const box = $('#relResult');
      const id = select.value;
      if (!id) { box.innerHTML = ''; return; }
      box.innerHTML = relationResultHTML(id);
    };
    select.addEventListener('change', render);
    if (sel) render();
  }

  function relationResultHTML(otherId) {
    const other = getPerson(otherId);
    const root = getPerson(state.rootId);
    if (!other || !root) return '';
    const rel = relationTo(state.rootId, otherId);
    if (!rel.name) {
      return `<div class="rel-result"><p class="rel-big rel-none">Aucun lien de parenté trouvé pour le moment.</p><p class="form-hint">Ajoutez les parents, conjoints ou enfants qui les relient pour découvrir le lien.</p></div>`;
    }
    const chips = (rel.path || []).map(pid => {
      const per = getPerson(pid);
      if (!per) return '';
      return `<span class="chip${pid === state.rootId ? ' me' : ''}">${esc(pid === state.rootId ? 'Vous' : fullName(per))}</span>`;
    }).filter(Boolean).join('<span class="arrow">→</span>');
    return `
      <div class="rel-result">
        <p class="rel-big">${esc(other.first)} est ${esc(rel.name)}.</p>
        ${chips ? `<div class="rel-path">${chips}</div>` : ''}
      </div>`;
  }

  /* ================= Tree ================= */
  function computeGenerations() {
    const rel = graph();
    const gen = new Map();
    const queue = [];
    const assign = (id, g) => { if (gen.has(id)) return; gen.set(id, g); queue.push(id); };
    if (state.rootId && rel.has(state.rootId)) assign(state.rootId, 0);
    else if (state.persons[0]) assign(state.persons[0].id, 0);
    for (;;) {
      while (queue.length) {
        const id = queue.shift(), g = gen.get(id), r = rel.get(id);
        for (const pid of r.parents) assign(pid, g - 1);
        for (const cid of r.children) assign(cid, g + 1);
        for (const sid of r.spouses) assign(sid, g);
      }
      const next = state.persons.find(p => !gen.has(p.id));
      if (!next) break;
      assign(next.id, 0);
    }
    return gen;
  }

  function orderedRows() {
    const gen = computeGenerations();
    const gens = Array.from(new Set(gen.values())).sort((a, b) => a - b);
    const rows = new Map(gens.map(g => [g, []]));
    for (const p of state.persons) rows.get(gen.get(p.id)).push(p);

    for (const g of gens) {
      const row = rows.get(g);
      const prev = rows.get(g - 1) || [];
      const pos = new Map(prev.map((p, i) => [p.id, i]));
      row.forEach((p, i) => { p.__i = i; });
      const keyOf = (p) => {
        const ps = (p.parents || []).filter(id => pos.has(id));
        if (!ps.length) return null;
        return ps.reduce((s, id) => s + pos.get(id), 0) / ps.length;
      };
      row.sort((a, b) => {
        const ka = keyOf(a), kb = keyOf(b);
        if (ka === null && kb === null) return a.__i - b.__i;
        if (ka === null) return 1;
        if (kb === null) return -1;
        return ka - kb || a.__i - b.__i;
      });
      // Bring spouses next to each other
      const locked = new Set();
      for (let i = 0; i < row.length; i++) {
        const p = row[i];
        if (locked.has(p.id)) continue;
        for (const sid of p.spouses || []) {
          const j = row.findIndex(x => x.id === sid);
          if (j === -1 || j === i + 1 || j === i - 1 || locked.has(sid)) continue;
          if (j > i) {
            const [sp] = row.splice(j, 1);
            row.splice(i + 1, 0, sp);
          } else {
            const [sp] = row.splice(j, 1);
            row.splice(i, 0, sp);
          }
          locked.add(sid);
          break;
        }
      }
    }
    return { gens, rows };
  }

  function cardHTML(p) {
    const isRoot = p.id === state.rootId;
    const cls = ['person-card'];
    if (isRoot) cls.push('is-root');
    if (p.gender === 'F') cls.push('is-female');
    if (p.gender === 'M') cls.push('is-male');
    if (p.death) cls.push('is-deceased');
    const media = (p.photo ? '📷' : '') + (p.audio ? '🎙️' : '');
    return `
      <button type="button" class="${cls.join(' ')}" data-person="${esc(p.id)}">
        ${isRoot ? '<span class="pc-badge">Vous</span>' : ''}
        ${avatarHTML(p)}
        <span class="pc-info">
          <span class="pc-name">${esc(fullName(p))}</span>
          <span class="pc-meta">${esc(yearsText(p) || 'Dates inconnues')}</span>
          ${p.birthPlace ? `<span class="pc-meta">📍 ${esc(p.birthPlace)}</span>` : ''}
        </span>
        ${media ? `<span class="pc-dot-media">${media}</span>` : ''}
      </button>`;
  }

  function renderTree() {
    const canvas = $('#treeCanvas');
    const empty = $('#treeEmpty');
    if (!state.persons.length) {
      canvas.innerHTML = '';
      empty.hidden = false;
      return;
    }
    empty.hidden = true;
    const { gens, rows } = orderedRows();
    let html = '<svg id="treeLinks" aria-hidden="true"></svg>';
    for (const g of gens) {
      html += `<div class="gen-row" data-gen="${g}">` + rows.get(g).map(cardHTML).join('') + '</div>';
    }
    canvas.innerHTML = html;
    const sub = $('#treeSub');
    if (sub) {
      const n = state.persons.length;
      sub.textContent = n === 1
        ? "Touchez une personne pour voir sa fiche, ou ajoutez un proche pour commencer."
        : `${n} personne${n > 1 ? 's' : ''} dans l'arbre. Touchez une personne pour voir sa fiche.`;
    }
    requestAnimationFrame(drawLinks);
  }

  function drawLinks() {
    const canvas = $('#treeCanvas');
    const svg = $('#treeLinks');
    if (!canvas || !svg || $('#view-tree').hidden) return;
    const cRect = canvas.getBoundingClientRect();
    const cards = new Map();
    $$('.person-card', canvas).forEach(el => {
      const r = el.getBoundingClientRect();
      cards.set(el.dataset.person, {
        left: r.left - cRect.left, right: r.right - cRect.left,
        top: r.top - cRect.top, bottom: r.bottom - cRect.top,
        cx: r.left - cRect.left + r.width / 2, cy: r.top - cRect.top + r.height / 2,
      });
    });
    svg.setAttribute('width', canvas.offsetWidth);
    svg.setAttribute('height', canvas.offsetHeight);
    const parts = [];
    const seenUnion = new Set();

    for (const p of state.persons) {
      const r = cards.get(p.id);
      if (!r) continue;
      const parents = (p.parents || []).filter(pid => cards.has(pid));
      if (parents.length) {
        let sx, sy;
        const a = cards.get(parents[0]);
        if (parents.length >= 2) {
          const b = cards.get(parents[1]);
          sx = (a.cx + b.cx) / 2; sy = Math.max(a.bottom, b.bottom);
        } else { sx = a.cx; sy = a.bottom; }
        const tx = r.cx, ty = r.top;
        const midY = sy + (ty - sy) / 2;
        parts.push(`<path d="M${sx.toFixed(1)},${sy.toFixed(1)} C${sx.toFixed(1)},${midY.toFixed(1)} ${tx.toFixed(1)},${midY.toFixed(1)} ${tx.toFixed(1)},${ty.toFixed(1)}" fill="none" stroke="#b08968" stroke-width="2" stroke-linecap="round"/>`);
      }
      for (const sid of p.spouses || []) {
        const key = p.id < sid ? p.id + '|' + sid : sid + '|' + p.id;
        if (seenUnion.has(key)) continue;
        const s = cards.get(sid);
        if (!s) continue;
        if (Math.abs(s.top - r.top) > 8) continue;
        seenUnion.add(key);
        const left = r.cx < s.cx ? r : s, right = r.cx < s.cx ? s : r;
        parts.push(`<path d="M${left.right.toFixed(1)},${left.cy.toFixed(1)} L${right.left.toFixed(1)},${right.cy.toFixed(1)}" fill="none" stroke="#c96f3b" stroke-width="3" stroke-linecap="round"/>`);
        parts.push(`<circle cx="${((left.right + right.left) / 2).toFixed(1)}" cy="${left.cy.toFixed(1)}" r="4" fill="#e0a526" stroke="#fffdf9" stroke-width="2"/>`);
      }
    }
    svg.innerHTML = parts.join('');
  }

  /* ================= Calendar ================= */
  const calCursor = (() => { const d = new Date(); return { y: d.getFullYear(), m: d.getMonth() }; })();

  function monthEvents(y, m) {
    const list = [];
    for (const p of state.persons) {
      const b = parseISO(p.birth);
      if (b && b.getMonth() === m) {
        const age = y - b.getFullYear();
        const dead = !!parseISO(p.death);
        const big = !dead && age > 0 && age % 10 === 0 && age >= 10;
        list.push({
          day: b.getDate(), type: 'birth', icon: dead ? '🕯️' : '🎂', big, personId: p.id,
          title: dead ? `${fullName(p)} aurait eu ${age} ans` : `${fullName(p)} fête ses ${age} ans`,
          sub: dead ? 'Anniversaire de naissance' : `${age} an${age > 1 ? 's' : ''}${p.birthPlace ? ' · ' + p.birthPlace : ''}`,
        });
      }
      const d = parseISO(p.death);
      if (d && d.getMonth() === m) {
        const n = y - d.getFullYear();
        list.push({
          day: d.getDate(), type: 'memory', icon: '🕯️', big: false, personId: p.id,
          title: `En mémoire de ${fullName(p)}`,
          sub: n > 0 ? `${n} an${n > 1 ? 's' : ''} déjà` : 'Commémoration',
        });
      }
    }
    for (const u of state.unions || []) {
      const d = parseISO(u.date);
      if (!d || d.getMonth() !== m) continue;
      const a = getPerson(u.a), b = getPerson(u.b);
      if (!a || !b) continue;
      const n = y - d.getFullYear();
      if (n < 1) continue;
      const big = n === 25 || n === 50 || n === 60 || n === 70 || (n % 10 === 0 && n >= 10);
      list.push({
        day: d.getDate(), type: 'union', icon: '💍', big, personId: a.id, personId2: b.id,
        title: `${fullName(a)} et ${fullName(b)} fêtent leurs ${n} ans de mariage`,
        sub: n === 50 ? "Noces d'or · grand jour" : (u.place ? `Mariage · ${u.place}` : 'Anniversaire de mariage'),
      });
    }
    list.sort((a, b) => a.day - b.day || a.title.localeCompare(b.title));
    return list;
  }

  function renderCalendar() {
    const { y, m } = calCursor;
    const title = new Date(y, m, 1).toLocaleDateString('fr-FR', { month: 'long', year: 'numeric' });
    $('#calTitle').textContent = title;

    const first = new Date(y, m, 1);
    const offset = (first.getDay() + 6) % 7; // Monday first
    const daysInMonth = new Date(y, m + 1, 0).getDate();
    const today = new Date();
    const events = monthEvents(y, m);
    const byDay = new Map();
    for (const ev of events) {
      if (!byDay.has(ev.day)) byDay.set(ev.day, []);
      byDay.get(ev.day).push(ev);
    }

    const dows = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
    let grid = dows.map(d => `<div class="cal-dow">${d}</div>`).join('');
    for (let i = 0; i < offset; i++) grid += '<div class="cal-cell is-empty"></div>';
    for (let d = 1; d <= daysInMonth; d++) {
      const evs = byDay.get(d) || [];
      const isToday = today.getFullYear() === y && today.getMonth() === m && today.getDate() === d;
      const cls = ['cal-cell'];
      if (isToday) cls.push('is-today');
      if (evs.length) cls.push('has-event');
      if (evs.some(e => e.big)) cls.push('big');
      grid += `<div class="${cls.join(' ')}">${d}${evs.length ? `<div class="cal-dots">${evs.map(e => `<i class="${e.type}" title="${esc(e.title)}"></i>`).join('')}</div>` : ''}</div>`;
    }
    $('#calGrid').innerHTML = grid;

    const box = $('#calEvents');
    if (!events.length) {
      box.innerHTML = '<p class="cal-empty">Aucun anniversaire, mariage ou commémoration ce mois-ci.</p>';
      return;
    }
    box.innerHTML = events.map(e =>
      `<button type="button" class="cal-event${e.big ? ' big' : ''}" data-open-person="${esc(e.personId)}">
        <span class="cal-ev-icon">${e.icon}</span>
        <span class="cal-ev-text"><strong>${esc(e.title)}</strong><small>${esc(e.sub)}</small></span>
        <span class="cal-ev-date">${e.day} ${esc(title.split(' ')[0])}</span>
      </button>`).join('');
  }

  /* ================= Places ================= */
  function renderPlaces() {
    const map = new Map();
    for (const p of state.persons) {
      const place = (p.birthPlace || '').trim();
      if (!place) continue;
      const key = place.toLowerCase();
      if (!map.has(key)) map.set(key, { name: place, persons: [] });
      map.get(key).persons.push(p);
    }
    const groups = Array.from(map.values()).sort((a, b) => b.persons.length - a.persons.length || a.name.localeCompare(b.name));
    const grid = $('#placesGrid'), empty = $('#placesEmpty');
    if (!groups.length) {
      grid.innerHTML = '';
      empty.hidden = false;
      return;
    }
    empty.hidden = true;
    grid.innerHTML = groups.map(g => `
      <article class="place-card">
        <div class="place-head">
          <span class="place-name">📍 ${esc(g.name)}</span>
          <span class="place-count">${g.persons.length} proche${g.persons.length > 1 ? 's' : ''}</span>
        </div>
        <div class="place-people">
          ${g.persons.map(p => `<button type="button" class="chip-person" data-open-person="${esc(p.id)}">${avatarHTML(p)}${esc(fullName(p))}</button>`).join('')}
        </div>
      </article>`).join('');
  }

  /* ================= Export / Import / Install ================= */
  function exportData() {
    const blob = new Blob([JSON.stringify(state, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    const d = new Date();
    a.href = url;
    a.download = `racines-sauvegarde-${toISO(d)}.json`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    toast('Sauvegarde exportée.');
  }

  /* --- ZIP export (no dependency: stored entries + CRC32) --- */
  const CRC_TABLE = (() => {
    const t = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
      let c = n;
      for (let k = 0; k < 8; k++) c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      t[n] = c >>> 0;
    }
    return t;
  })();
  function crc32(bytes) {
    let c = 0xFFFFFFFF;
    for (let i = 0; i < bytes.length; i++) c = CRC_TABLE[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
    return (c ^ 0xFFFFFFFF) >>> 0;
  }
  function makeZip(files) {
    const enc = new TextEncoder();
    const parts = [], central = [];
    let offset = 0;
    const now = new Date();
    const dosTime = ((now.getHours() & 31) << 11) | ((now.getMinutes() & 63) << 5) | ((now.getSeconds() >> 1) & 31);
    const dosDate = (((now.getFullYear() - 1980) & 127) << 9) | (((now.getMonth() + 1) & 15) << 5) | (now.getDate() & 31);
    for (const f of files) {
      const name = enc.encode(f.name);
      const data = f.data;
      const crc = crc32(data);
      const local = new DataView(new ArrayBuffer(30));
      local.setUint32(0, 0x04034b50, true);
      local.setUint16(4, 20, true);
      local.setUint16(6, 0x0800, true); // UTF-8 file names
      local.setUint16(8, 0, true);      // stored (no compression)
      local.setUint16(10, dosTime, true);
      local.setUint16(12, dosDate, true);
      local.setUint32(14, crc, true);
      local.setUint32(18, data.length, true);
      local.setUint32(22, data.length, true);
      local.setUint16(26, name.length, true);
      local.setUint16(28, 0, true);
      parts.push(new Uint8Array(local.buffer), name, data);
      const cd = new DataView(new ArrayBuffer(46));
      cd.setUint32(0, 0x02014b50, true);
      cd.setUint16(4, 20, true);
      cd.setUint16(6, 20, true);
      cd.setUint16(8, 0x0800, true);
      cd.setUint16(10, 0, true);
      cd.setUint16(12, dosTime, true);
      cd.setUint16(14, dosDate, true);
      cd.setUint32(16, crc, true);
      cd.setUint32(20, data.length, true);
      cd.setUint32(24, data.length, true);
      cd.setUint16(28, name.length, true);
      cd.setUint32(42, offset, true);
      central.push(new Uint8Array(cd.buffer), name);
      offset += 30 + name.length + data.length;
    }
    const centralSize = central.reduce((n, p) => n + p.length, 0);
    const end = new DataView(new ArrayBuffer(22));
    end.setUint32(0, 0x06054b50, true);
    end.setUint16(8, files.length, true);
    end.setUint16(10, files.length, true);
    end.setUint32(12, centralSize, true);
    end.setUint32(16, offset, true);
    return new Blob([...parts, ...central, new Uint8Array(end.buffer)], { type: 'application/zip' });
  }
  function dataURLToBytes(dataUrl) {
    const i = dataUrl.indexOf(',');
    if (i < 0) return null;
    const mimeMatch = /^data:([^;,]+)/.exec(dataUrl.slice(0, i));
    try {
      const bin = atob(dataUrl.slice(i + 1));
      const bytes = new Uint8Array(bin.length);
      for (let k = 0; k < bin.length; k++) bytes[k] = bin.charCodeAt(k);
      return { bytes, mime: mimeMatch ? mimeMatch[1] : '' };
    } catch (err) { return null; }
  }
  const EXT_BY_MIME = {
    'image/jpeg': 'jpg', 'image/jpg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/gif': 'gif',
    'audio/webm': 'webm', 'audio/mp4': 'm4a', 'audio/ogg': 'ogg', 'audio/mpeg': 'mp3', 'audio/wav': 'wav', 'audio/x-wav': 'wav', 'audio/mp3': 'mp3'
  };
  const slug = (s) => String(s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');

  function exportZip() {
    if (!state.persons.length) { toast("L'arbre est vide : ajoutez d'abord une personne."); return; }
    const enc = new TextEncoder();
    const files = [];
    let nbPhotos = 0, nbVoix = 0;
    const personnes = state.persons.map(p => {
      const out = { ...p };
      const base = `${slug(fullName(p)) || 'personne'}-${p.id}`;
      if (typeof p.photo === 'string' && p.photo.startsWith('data:')) {
        const d = dataURLToBytes(p.photo);
        if (d) {
          const name = `photos/${base}.${EXT_BY_MIME[d.mime] || 'jpg'}`;
          files.push({ name, data: d.bytes });
          out.photo = name;
          nbPhotos++;
        }
      }
      if (typeof p.audio === 'string' && p.audio.startsWith('data:')) {
        const d = dataURLToBytes(p.audio);
        if (d) {
          const name = `voix/${base}.${EXT_BY_MIME[d.mime] || 'webm'}`;
          files.push({ name, data: d.bytes });
          out.audio = name;
          nbVoix++;
        }
      }
      return out;
    });
    const archive = {
      application: 'Racines',
      famille: state.settings.familyName || '',
      exporteLe: toISO(new Date()),
      personnes,
      liens: state.unions
    };
    files.unshift({ name: 'arbre.json', data: enc.encode(JSON.stringify(archive, null, 2)) });
    const readme = [
      "Racines - export de l'arbre familial",
      'Famille : ' + (state.settings.familyName || '(non renseignee)'),
      'Date : ' + toISO(new Date()),
      '',
      'Contenu du fichier ZIP :',
      '- arbre.json : personnes, dates, lieux, histoires et liens.',
      '  Dans les liens, a et b sont les identifiants de deux personnes',
      '  (union, avec la date et le lieu du mariage).',
      '  Le champ photo donne le chemin de la photo dans photos/.',
      '  Le champ audio donne le chemin de la voix dans voix/.',
      '- photos/ : une photo par personne (' + nbPhotos + ').',
      '- voix/ : un enregistrement de voix par personne (' + nbVoix + ').',
      '',
      'Le fichier ZIP ne se reimporte pas dans Racines :',
      'pour une sauvegarde reimportable, utilisez "Exporter mes donnees".',
      ''
    ].join('\n');
    files.push({ name: 'lisez-moi.txt', data: enc.encode(readme) });
    const blob = makeZip(files);
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    const d = new Date();
    a.href = url;
    a.download = `racines-arbre-${toISO(d)}.zip`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    const total = `${state.persons.length} personne${state.persons.length > 1 ? 's' : ''}, ${state.unions.length} lien${state.unions.length > 1 ? 's' : ''}, ${nbPhotos} photo${nbPhotos > 1 ? 's' : ''}, ${nbVoix} voix`;
    toast(`Arbre exporté en ZIP (${total}).`);
  }

  function importData(file) {
    const reader = new FileReader();
    reader.onerror = () => toast('Impossible de lire ce fichier.');
    reader.onload = async () => {
      try {
        const parsed = JSON.parse(String(reader.result));
        if (!parsed || !Array.isArray(parsed.persons)) throw new Error('format');
        if (state.persons.length && !confirm("Importer cette sauvegarde remplacera l'arbre actuel. Continuer ?")) return;
        state = normalizeState(parsed);
        await DB.set('state', state);
        if (state.persons.length) { showApp(); switchView('tree'); toast(`Arbre importé : ${state.persons.length} personne${state.persons.length > 1 ? 's' : ''}.`); }
        else { showLanding(); toast('Sauvegarde importée, mais elle ne contient personne.'); }
      } catch (err) {
        toast("Ce fichier n'est pas une sauvegarde Racines valide.");
      }
    };
    reader.readAsText(file);
  }

  let deferredPrompt = null;
  function setupInstall() {
    window.addEventListener('beforeinstallprompt', (e) => {
      e.preventDefault();
      deferredPrompt = e;
      const btn = $('#installBtn');
      if (btn) btn.hidden = false;
    });
    window.addEventListener('appinstalled', () => {
      deferredPrompt = null;
      const btn = $('#installBtn');
      if (btn) btn.hidden = true;
      toast("Racines est installée sur votre appareil.");
    });
  }

  /* ================= Events & init ================= */
  function bindEvents() {
    // Landing
    $('#familyForm').addEventListener('submit', (e) => {
      e.preventDefault();
      const name = $('#familyName').value.trim();
      if (name) state.settings.familyName = name;
      openOnboarding(name);
    });
    $('#navOpenApp').addEventListener('click', () => {
      if (state.persons.length) showApp(); else openOnboarding('');
    });
    $('#sigStart').addEventListener('click', () => openOnboarding($('#familyName') ? $('#familyName').value.trim() : ''));
    $('#ctaStart').addEventListener('click', () => openOnboarding($('#familyName') ? $('#familyName').value.trim() : ''));

    // App navigation
    document.addEventListener('click', (e) => {
      const viewBtn = e.target.closest('[data-view]');
      if (viewBtn) { switchView(viewBtn.dataset.view); return; }
      const card = e.target.closest('[data-person]');
      if (card) { openPersonDetail(card.dataset.person); return; }
      const openBtn = e.target.closest('[data-open-person]');
      if (openBtn) { openPersonDetail(openBtn.dataset.openPerson); return; }
      if (e.target.closest('[data-close-modal]')) { closeModal(); return; }
    });
    $('#addPersonTop').addEventListener('click', () => openPersonForm({}));
    $('#addPersonBottom').addEventListener('click', () => openPersonForm({}));
    $('#treeAddBtn').addEventListener('click', () => openPersonForm({}));
    $('#relationTop').addEventListener('click', () => openRelation());
    $('#relationBottom').addEventListener('click', () => openRelation());

    // Menu
    const menu = $('#menu'), menuBtn = $('#menuBtn');
    menuBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      menu.hidden = !menu.hidden;
      menuBtn.setAttribute('aria-expanded', String(!menu.hidden));
    });
    document.addEventListener('click', (e) => {
      if (!menu.hidden && !e.target.closest('.menu-wrap')) { menu.hidden = true; menuBtn.setAttribute('aria-expanded', 'false'); }
    });
    $('#installBtn').addEventListener('click', async () => {
      menu.hidden = true;
      if (!deferredPrompt) { toast('Utilisez le menu de votre navigateur : « Installer l\'application ».'); return; }
      deferredPrompt.prompt();
      try { await deferredPrompt.userChoice; } catch (err) { /* ignore */ }
      deferredPrompt = null;
      $('#installBtn').hidden = true;
    });
    $('#exportBtn').addEventListener('click', () => { menu.hidden = true; exportData(); });
    $('#exportZipBtn').addEventListener('click', () => { menu.hidden = true; exportZip(); });
    $('#importBtn').addEventListener('click', () => { menu.hidden = true; $('#importInput').click(); });
    $('#importInput').addEventListener('change', (e) => {
      const file = e.target.files && e.target.files[0];
      if (file) importData(file);
      e.target.value = '';
    });
    $('#resetBtn').addEventListener('click', async () => {
      menu.hidden = true;
      if (!confirm("Effacer toutes les personnes, photos et enregistrements ? Cette action est définitive.")) return;
      state = { persons: [], unions: [], rootId: null, settings: { familyName: '' } };
      await DB.set('state', state);
      closeModal();
      showLanding();
      toast('Toutes les données ont été effacées.');
    });

    // Calendar nav
    $('#calPrev').addEventListener('click', () => {
      calCursor.m--; if (calCursor.m < 0) { calCursor.m = 11; calCursor.y--; }
      renderCalendar();
    });
    $('#calNext').addEventListener('click', () => {
      calCursor.m++; if (calCursor.m > 11) { calCursor.m = 0; calCursor.y++; }
      renderCalendar();
    });
    $('#calToday').addEventListener('click', () => {
      const now = new Date(); calCursor.y = now.getFullYear(); calCursor.m = now.getMonth();
      renderCalendar();
    });

    // Global keys
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        if (!$('#modal').hidden) closeModal();
        if (!menu.hidden) menu.hidden = true;
      }
    });
    window.addEventListener('resize', debounce(() => { if (!$('#app').hidden && currentView === 'tree') drawLinks(); }, 120));
  }

  async function init() {
    bindEvents();
    setupInstall();
    try {
      const saved = await DB.get('state');
      if (saved) state = normalizeState(saved);
    } catch (err) { /* storage unavailable: start fresh */ }
    if (state.persons.length && state.rootId) {
      showApp();
      switchView('tree');
    } else {
      showLanding();
    }
    if ('serviceWorker' in navigator) {
      const registerSW = () => navigator.serviceWorker.register('sw.js').catch(() => { /* offline mode unavailable */ });
      if (document.readyState === 'complete') registerSW();
      else window.addEventListener('load', registerSW);
    }
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
