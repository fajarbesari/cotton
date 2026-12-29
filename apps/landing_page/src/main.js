import './styles/main.css';

// Sticky header shadow
const header = document.getElementById('site-header');
const onScroll = () => {
  if (!header) return;
  header.classList.toggle('scrolled', window.scrollY > 8);
};
window.addEventListener('scroll', onScroll, { passive: true });
onScroll();

// Mobile nav toggle
const toggle = document.getElementById('nav-toggle');
const menu = document.getElementById('nav-menu');

function setMenu(open) {
  if (!toggle || !menu) return;
  toggle.classList.toggle('active', open);
  menu.classList.toggle('open', open);
  toggle.setAttribute('aria-expanded', String(open));
  toggle.setAttribute('aria-label', open ? 'Close menu' : 'Open menu');
  document.body.classList.toggle('nav-open', open);
}

if (toggle && menu) {
  toggle.addEventListener('click', () => {
    const isOpen = toggle.getAttribute('aria-expanded') === 'true';
    setMenu(!isOpen);
  });

  // Close menu when a nav link is clicked
  menu.querySelectorAll('a[href^="#"]').forEach((link) => {
    link.addEventListener('click', () => setMenu(false));
  });

  // Close on Escape
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && toggle.getAttribute('aria-expanded') === 'true') {
      setMenu(false);
      toggle.focus();
    }
  });

  // Close when clicking outside
  document.addEventListener('click', (e) => {
    const isOpen = toggle.getAttribute('aria-expanded') === 'true';
    if (!isOpen) return;
    const withinHeader = header && header.contains(e.target);
    if (!withinHeader) setMenu(false);
  });

  // Reset menu state on desktop resize
  let resizeTimer;
  window.addEventListener('resize', () => {
    window.clearTimeout(resizeTimer);
    resizeTimer = window.setTimeout(() => {
      if (window.innerWidth > 720) {
        setMenu(false);
        menu.classList.remove('open');
      }
    }, 100);
  });
}

// FAQ accordion
const faqItems = Array.from(document.querySelectorAll('.faq-item'));

faqItems.forEach((item) => {
  const btn = item.querySelector('.faq-question');
  const panel = item.querySelector('.faq-answer');
  if (!btn || !panel) return;

  // Start collapsed
  panel.style.maxHeight = '0px';

  btn.addEventListener('click', () => {
    const isOpen = btn.getAttribute('aria-expanded') === 'true';

    // Close others (single-open accordion)
    faqItems.forEach((other) => {
      const otherBtn = other.querySelector('.faq-question');
      const otherPanel = other.querySelector('.faq-answer');
      if (!otherBtn || !otherPanel) return;
      otherBtn.setAttribute('aria-expanded', 'false');
      other.classList.remove('active');
      otherPanel.style.maxHeight = '0px';
    });

    if (!isOpen) {
      btn.setAttribute('aria-expanded', 'true');
      item.classList.add('active');
      panel.style.maxHeight = panel.scrollHeight + 'px';
    }
  });
});

// Recalculate open FAQ height on resize
window.addEventListener('resize', () => {
  const openItem = document.querySelector('.faq-item.active .faq-answer');
  if (openItem) {
    openItem.style.maxHeight = openItem.scrollHeight + 'px';
  }
});

// Smooth-scroll offset for sticky header (for browsers that jump)
document.querySelectorAll('a[href^="#"]').forEach((anchor) => {
  anchor.addEventListener('click', function (e) {
    const targetId = this.getAttribute('href');
    if (!targetId || targetId === '#') return;
    const target = document.querySelector(targetId);
    if (!target) return;
    e.preventDefault();
    const headerH = header ? header.offsetHeight : 72;
    const top = target.getBoundingClientRect().top + window.scrollY - headerH - 12;
    const prefersReduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    window.scrollTo({ top: Math.max(top, 0), behavior: prefersReduced ? 'auto' : 'smooth' });
    // Update hash without jump
    history.pushState(null, '', targetId);
    // Move keyboard focus too, so the next Tab continues inside the target
    target.setAttribute('tabindex', '-1');
    target.focus({ preventScroll: true });
  });
});
