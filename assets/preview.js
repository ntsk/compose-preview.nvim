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
  var logSection = logBox && logBox.closest('details');
  if (logSection) logSection.addEventListener('toggle', scrollLog);
  var copyButton = document.getElementById('copy-log');
  function placeCopyButton() {
    if (!copyButton || !logBox) return;
    var scrolls = logBox.scrollHeight > logBox.clientHeight;
    var bar = scrolls ? Math.max(14, logBox.offsetWidth - logBox.clientWidth) : 0;
    copyButton.style.right = (8 + bar) + 'px';
  }
  placeCopyButton();
  window.addEventListener('resize', placeCopyButton);
  if (logSection) logSection.addEventListener('toggle', placeCopyButton);
  function copied(ok) {
    var state = ok ? 'copied' : 'failed';
    copyButton.classList.add(state);
    setTimeout(function () { copyButton.classList.remove(state); }, 1500);
  }
  function copyBySelection() {
    var range = document.createRange();
    range.selectNodeContents(logBox);
    var selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    var ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    selection.removeAllRanges();
    copied(ok);
  }
  if (copyButton && logBox) {
    copyButton.addEventListener('click', function () {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(logBox.textContent).then(function () { copied(true); }, copyBySelection);
      } else {
        copyBySelection();
      }
    });
  }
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
    placeCopyButton();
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
