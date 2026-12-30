(function () {
  var current = window.__composePreviewToken;
  if (!current) return;
  var loading = window.__composePreviewLoading === true;
  var key = 'compose-preview-scroll';
  var saved = sessionStorage.getItem(key);
  if (saved) window.scrollTo(0, parseInt(saved, 10) || 0);
  window.addEventListener('scroll', function () {
    sessionStorage.setItem(key, String(window.scrollY));
  });
  var logBox = document.getElementById('log');
  function scrollLog() {
    if (!logBox) return;
    var failures = document.getElementById('failures');
    logBox.scrollTop = failures ? failures.offsetTop - logBox.offsetTop : logBox.scrollHeight;
  }
  scrollLog();
  if (logBox && logBox.parentNode) logBox.parentNode.addEventListener('toggle', scrollLog);
  function probe(name, onload) {
    var script = document.createElement('script');
    script.src = name + '?t=' + Date.now();
    script.onload = function () {
      onload();
      script.remove();
    };
    script.onerror = function () { script.remove(); };
    document.head.appendChild(script);
  }
  function showProgress() {
    var progress = window.__composePreviewProgress;
    if (!progress) return;
    var step = document.getElementById('step');
    var log = document.getElementById('log');
    if (step && progress.step) step.textContent = progress.step;
    if (!log) return;
    var text = (progress.lines || []).join('\n');
    if (log.textContent === text) return;
    var pinned = log.scrollTop + log.clientHeight >= log.scrollHeight - 4;
    log.textContent = text;
    if (pinned) log.scrollTop = log.scrollHeight;
  }
  function tick() {
    probe('token.js', function () {
      if (window.__composePreviewLatest && window.__composePreviewLatest !== current) {
        location.reload();
      }
    });
    if (loading) probe('progress.js', showProgress);
  }
  if (loading) tick();
  setInterval(tick, loading ? 500 : 1500);
})();
