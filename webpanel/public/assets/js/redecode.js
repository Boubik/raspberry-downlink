/* "Decode again" on a capture's page, for the signed-in admin only (v1.20.0): asks /admin/redecode
 * what was saved of the pass, starts scripts/redecode.sh and follows it, then loads the page again. */
(function () {
  var box = document.getElementById('redecode');
  if (!box || !window.fetch) { return; }
  var btn = box.querySelector('.redecode-btn'), msg = box.querySelector('.redecode-msg');
  var D = box.dataset, pass = parseInt(D.pass, 10), waiting = false, misses = 0;

  function say(text) { msg.textContent = text; }

  function ask(opts) {
    return fetch('/admin/redecode' + (opts ? '' : '?pass_id=' + pass), Object.assign({ credentials: 'same-origin' }, opts))
      .then(function (r) { return r.json(); });
  }

  function what(can) {
    return can.map(function (c) {
      var p = c.split(' ');
      return (p[0] === 'sstv' ? 'SSTV' : D.tData) + ' ' + p[1] + ' MHz';
    }).join(', ');
  }

  function result(last) {
    if (last.state === 'error') { return D.tFail; }
    var t = new Date(last.time * 1000).toLocaleString([], { dateStyle: 'short', timeStyle: 'short' });
    return D.tDone.replace('{t}', t).replace('{s}', last.sstv).replace('{d}', last.data).replace('{f}', last.frames) +
      (last.kept ? ' ' + D.tKept : '');
  }

  // new pictures can have an old one's name: fetch them past the browser's cache, then show the page
  function reload() {
    var urls = [];
    document.querySelectorAll('.cap-card').forEach(function (a) { urls.push(a.href, a.querySelector('img').src); });
    Promise.all(urls.map(function (u) { return fetch(u, { cache: 'reload' }).catch(function () {}); }))
      .then(function () { window.location.reload(); });
  }

  function running() {
    waiting = true;
    btn.disabled = true;
    box.classList.add('is-busy');
    say(D.tRunning);
    setTimeout(poll, 3000);
  }

  function show(j) {
    box.hidden = false;
    if (j.running === pass) { running(); return; }
    var last = j.last && j.last.id === pass && j.last.state !== 'running' ? j.last : null;
    if (waiting && last && last.state === 'done') { reload(); return; }
    waiting = false;
    box.classList.remove('is-busy');
    btn.disabled = false;
    if (j.busy) { btn.disabled = true; say(D.tBusy); setTimeout(poll, 10000); return; }
    btn.hidden = !j.can.length;
    say(last ? result(last) : (j.can.length ? D.tHint.replace('{what}', what(j.can)) : D.tNone));
  }

  function poll() {
    ask().then(function (j) {
      if (!j.can) { throw new Error(j.error); }
      misses = 0;
      show(j);
    }).catch(function () {
      if (waiting && ++misses < 20) { setTimeout(poll, 5000); return; }     // the network, for a moment
      box.hidden = false;
      btn.disabled = false;
      box.classList.remove('is-busy');
      say(D.tFail);
    });
  }

  btn.addEventListener('click', function () {
    btn.disabled = true;
    ask({ method: 'POST', body: new URLSearchParams({ pass_id: pass, rd1_csrf: D.csrf }) }).then(function (j) {
      if (j.ok) { running(); return; }
      btn.disabled = false;
      say({ busy: D.tBusy, recording: D.tRecording, none: D.tNone }[j.error] || D.tFail);
    }).catch(function () { btn.disabled = false; say(D.tFail); });
  });

  poll();
})();
