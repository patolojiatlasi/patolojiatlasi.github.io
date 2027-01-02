window.addEventListener('DOMContentLoaded', function() {
  // "Case of The Day" exists only on the home page.
  const iframe = document.getElementById('randomIframe');
  if (!iframe) return;

  const isTr = (document.documentElement.lang || '').toLowerCase().startsWith('tr');
  const label = isTr ? 'Günün Vakası' : 'Case of The Day';

  function initRandomCase() {
    if (!Array.isArray(window.webPages) || window.webPages.length === 0) return;
    const url = window.webPages[Math.floor(Math.random() * window.webPages.length)];
    iframe.src = url;

    const heading = document.getElementById('heading');
    if (!heading) return;
    const headingLink = document.createElement('a');
    headingLink.href = url;
    headingLink.textContent = label;
    headingLink.target = '_blank';
    headingLink.rel = 'noopener';
    heading.textContent = '';
    heading.appendChild(headingLink);
  }

  if (Array.isArray(window.webPages)) {
    initRandomCase();
  } else {
    const s = document.createElement('script');
    s.src = 'webpages.js';
    s.defer = true;
    s.onload = initRandomCase;
    document.head.appendChild(s);
  }
});
