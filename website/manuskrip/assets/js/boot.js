/* Inisialisasi ringan tema terang monokrom editorial dan parameter ?nofx=1. */
(function () {
  try {
    var u = new URLSearchParams(location.search);
    var r = document.documentElement;
    r.classList.remove('no-js');
    r.classList.add('js');
    if (u.get('nofx') === '1') r.classList.add('nofx');
    r.setAttribute('data-theme', 'light');
  } catch (_) {}
})();
