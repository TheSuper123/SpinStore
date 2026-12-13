'use strict'
function compatibility(ua, touch, pl) {
  const ipad = /iPad/.test(ua) || (/Macintosh/.test(ua) && touch > 1)
  if (!ipad && !/iPhone/.test(ua)) return pl ? 'Otwórz na iPhonie lub iPadzie' : 'Open on iPhone or iPad'
  const version = ua.match(/OS (\d+)[_.]/)
  const name = ipad ? 'iPad' : 'iPhone'
  if (version && Number(version[1]) < 17) return name + (pl ? ' · zbyt stary system dla trybu lokalnego' : ' · too old for local mode')
  return name + (pl ? ' · sprawdź wersję systemu i profil' : ' · verify OS and profile')
}
if (typeof document === 'undefined') module.exports = compatibility
else {
  let pl = navigator.language.startsWith('pl')
  const lang = document.querySelector('#lang')
  const install = document.querySelector('#install')
  const limit = document.querySelector('#limit')
  const labels = [...document.querySelectorAll('[data-pl]')].map(e => [e, e.textContent])
  function render() {
    document.documentElement.lang = pl ? 'pl' : 'en'
    lang.textContent = pl ? 'EN' : 'PL'
    for (const [e, en] of labels) e.textContent = pl ? e.dataset.pl : en
    document.querySelector('#device').textContent = compatibility(navigator.userAgent, navigator.maxTouchPoints, pl)
  }
  lang.onclick = () => { pl = !pl; render() }
  install.onclick = () => {
    limit.hidden = !limit.hidden
    install.setAttribute('aria-expanded', String(!limit.hidden))
  }
  render()
}
