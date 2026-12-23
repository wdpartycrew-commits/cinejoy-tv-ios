import Foundation

let cinejoyRemoteJS = #"""
(function () {
  // Bridge the Android MediaBridge JavascriptInterface to WKScriptMessageHandler.
  if (!window.CinejoyMedia) {
    window.CinejoyMedia = {
      onState: function (json) {
        try { window.webkit.messageHandlers.cinejoyMedia.postMessage(json); } catch (e) {}
      }
    };
  }
  // Add the title for iOS Now Playing / Control Center.
  var originalOnState = window.CinejoyMedia.onState;
  window.CinejoyMedia.onState = function (json) {
    try {
      var o = JSON.parse(json);
      var h = document.querySelector('h1');
      o.title = ((h && h.innerText) || document.title || 'Cinejoy').trim();
      json = JSON.stringify(o);
    } catch (e) {}
    originalOnState(json);
  };
  // CSS-based chrome removal so it also covers SPA re-renders.
  if (!document.getElementById('cinejoy-hide-chrome')) {
    var s = document.createElement('style');
    s.id = 'cinejoy-hide-chrome';
    s.textContent = 'button[aria-label="Chat"],a[aria-label="Chat"],'
      + 'footer a[href^="mailto:"],button.sign-in,'
      + '[role="dialog"][aria-label="You"] .min-w-0{display:none!important}';
    (document.head || document.documentElement).appendChild(s);
  }
})();
            (function () {
              if (window.__cinejoyTvRemote) return;
              window.__cinejoyTvRemote = true;

              // Make DPAD focus clearly visible on the TV screen.
              var focusStyle = document.createElement('style');
              focusStyle.textContent = ':focus-visible{outline:3px solid #95ff50 !important;'
                  + 'outline-offset:3px !important;'
                  + 'box-shadow:0 0 0 6px rgba(149,255,80,.25) !important;'
                  + 'border-radius:6px !important}';
              if (document.head) document.head.appendChild(focusStyle);

              var HIDE_MS = window.__cinejoyHideMs || 3500;
              var timer = null;
              var isHidden = false;

              function video() {
                return document.querySelector('.player-root video')
                    || document.querySelector('video');
              }

              function uiElements() {
                var root = document.querySelector('.player-root');
                if (!root) return [];
                return Array.prototype.filter.call(root.children, function (el) {
                  var c = String(el.className || '');
                  return c.indexOf('absolute top-0') !== -1
                      || c.indexOf('absolute bottom-0') !== -1
                      || c.indexOf('bg-gradient-to-b') !== -1
                      || c.indexOf('justify-center') !== -1;
                });
              }

              function apply(hide) {
                isHidden = hide;
                uiElements().forEach(function (el) {
                  el.style.setProperty('transition', 'opacity 220ms ease', 'important');
                  el.style.setProperty('opacity', hide ? '0' : '1', 'important');
                  el.style.setProperty('visibility', hide ? 'hidden' : 'visible', 'important');
                  el.style.setProperty('pointer-events', hide ? 'none' : '', 'important');
                });
              }

              function clearTimer() {
                if (timer) { clearTimeout(timer); timer = null; }
              }

              function schedule() {
                clearTimer();
                var v = video();
                if (!v || v.paused) return;
                timer = setTimeout(function () { apply(true); }, HIDE_MS);
              }

              function show() {
                apply(false);
                schedule();
              }

              function toggle() {
                var v = video();
                if (!v) return;
                if (v.paused) v.play(); else v.pause();
                show();
              }

              function seek(seconds) {
                var v = video();
                if (!v) return;
                v.currentTime = Math.max(0, Math.min(
                    v.duration || Number.MAX_VALUE, v.currentTime + seconds));
                show();
              }

              // The site reacts to a pointer sequence rather than a bare click.
              function activate(el) {
                try {
                  var r = el.getBoundingClientRect();
                  var x = r.left + r.width / 2;
                  var y = r.top + r.height / 2;
                  el.dispatchEvent(new PointerEvent('pointerdown', {
                    bubbles: true, pointerType: 'mouse', clientX: x, clientY: y,
                    isPrimary: true
                  }));
                  el.dispatchEvent(new PointerEvent('pointerup', {
                    bubbles: true, pointerType: 'mouse', clientX: x, clientY: y,
                    isPrimary: true
                  }));
                  el.dispatchEvent(new MouseEvent('click', {
                    bubbles: true, clientX: x, clientY: y
                  }));
                } catch (ignored) { }
              }

              // Some site actions are plain clickable divs, so the remote cannot reach them.
              // Make the skip/next overlays focusable and activatable with OK.
              function overlayActions(re) {
                re = re || /skip recap|skip intro|skip credits|next episode|next ep/i;
                var all = document.querySelectorAll('button,[role=button],a,div,span');
                var matches = Array.prototype.filter.call(all, function (el) {
                  var text = ((el.innerText || el.textContent || '') + ' '
                      + (el.getAttribute('aria-label') || '') + ' '
                      + (el.title || '')).trim();
                  return re.test(text) && el.getClientRects().length > 0;
                });
                matches.sort(function (a, b) {
                  return (a.innerText || a.textContent || '').length
                      - (b.innerText || b.textContent || '').length;
                });
                return matches;
              }

              function enableOverlayActions() {
                overlayActions().forEach(function (el) {
                  if (el.getAttribute('role') !== 'button') {
                    el.setAttribute('role', 'button');
                  }
                  if (el.tabIndex < 0) {
                    el.tabIndex = 0;
                  }
                  if (!el.__cinejoyActionBound) {
                    el.__cinejoyActionBound = true;
                    el.addEventListener('keydown', function (e) {
                      if (e.repeat || (e.key !== 'Enter' && e.key !== ' ')) return;
                      e.preventDefault();
                      e.stopPropagation();
                      activate(el);
                    });
                  }
                });
              }

              function overlayAction() {
                var list = overlayActions();
                return list.length ? list[0] : null;
              }

              // The TV box maps up/down to volume, so we move focus ourselves.
              // Only real controls plus the OUTERMOST clickable card are focus stops;
              // including every pointer-cursor span made titles/playtime separate stops.
              function focusableElements() {
                var all = Array.prototype.slice.call(document.querySelectorAll(
                    'button,a[href],[role=button],[tabindex]:not([tabindex="-1"]),input,select,textarea'));
                var pointer = Array.prototype.filter.call(
                    document.querySelectorAll('div,li'), function (el) {
                      return getComputedStyle(el).cursor === 'pointer';
                    });
                pointer.forEach(function (el) {
                  var r = el.getBoundingClientRect();
                  if (r.width > window.innerWidth * 0.9
                      || r.height > window.innerHeight * 0.6) return;
                  var p = el.parentElement;
                  while (p && p !== document.body) {
                    if (getComputedStyle(p).cursor === 'pointer') return;
                    p = p.parentElement;
                  }
                  all.push(el);
                });
                var seen = [];
                return all.filter(function (el) {
                  if (seen.indexOf(el) >= 0) return false;
                  seen.push(el);
                  if (!el.getClientRects().length || el.disabled
                      || el.getAttribute('aria-hidden') === 'true') return false;
                  if (el.tabIndex < 0) el.tabIndex = 0;
                  return true;
                });
              }

              function centerOf(r) {
                return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
              }

              // Spatial navigation: DOWN picks the nearest control below, preferring the
              // same column. The old top-sorted list made DOWN jump sideways in a row.
              function moveFocus(direction) {
                var list = focusableElements();
                if (!list.length) return false;
                var current = document.activeElement;
                if (!current || list.indexOf(current) < 0) current = list[0];
                var cc = centerOf(current.getBoundingClientRect());
                var best = null;
                var bestScore = Infinity;
                list.forEach(function (el) {
                  if (el === current) return;
                  var r = el.getBoundingClientRect();
                  if (!r.width || !r.height) return;
                  var c = centerOf(r);
                  var dy = c.y - cc.y;
                  if (direction === 'down' ? dy <= 8 : dy >= -8) return;
                  var score = Math.abs(dy) + Math.abs(c.x - cc.x) * 1.5;
                  if (score < bestScore) {
                    bestScore = score;
                    best = el;
                  }
                });
                if (!best) return false;
                try {
                  best.focus({ preventScroll: true });
                } catch (ignored) {
                  best.focus();
                }
                try {
                  best.scrollIntoView({ block: 'nearest', inline: 'nearest' });
                } catch (ignored) { }
                show();
                return true;
              }

              // First-run "Good news!" dialog: confirm it automatically with the remote.
              function dismissIntro() {
                var buttons = Array.prototype.filter.call(
                    document.querySelectorAll('button,[role=button],a'), function (b) {
                      var text = (b.innerText || '') + ' ' + (b.getAttribute('aria-label') || '');
                      return /got it/i.test(text);
                    });
                if (!buttons.length) return false;
                activate(buttons[0]);
                return true;
              }

              var introTries = 0;
              var introTimer = setInterval(function () {
                if (dismissIntro() || ++introTries > 20) clearInterval(introTimer);
              }, 500);
              dismissIntro();

              function reportState() {
                var v = video();
                if (!v || !window.CinejoyMedia) return;
                window.CinejoyMedia.onState(JSON.stringify({
                  playing: !v.paused,
                  position: Math.round(v.currentTime * 1000),
                  duration: Math.round((v.duration || 0) * 1000)
                }));
              }

              var problemCount = 0;
              var waitTimer = null;
              function handleProblem() {
                problemCount++;
                var buttons = Array.prototype.filter.call(
                    document.querySelectorAll('button,[role=button]'), function (b) {
                      var text = (b.getAttribute('aria-label') || '') + ' '
                          + (b.title || '') + ' ' + (b.innerText || '');
                      return /servers?/i.test(text);
                    });
                if (buttons.length && problemCount <= 3) {
                  setTimeout(function () { activate(buttons[0]); }, 400);
                } else if (problemCount > 3) {
                  location.reload();
                }
              }

              function watchVideo(v) {
                if (!v || v.__cinejoyWatched) return;
                v.__cinejoyWatched = true;
                v.addEventListener('error', handleProblem);
                v.addEventListener('waiting', function () {
                  clearTimeout(waitTimer);
                  waitTimer = setTimeout(handleProblem, 8000);
                });
                v.addEventListener('playing', function () {
                  clearTimeout(waitTimer);
                  problemCount = 0;
                });
              }

              setInterval(function () {
                watchVideo(video());
                reportState();
                enableOverlayActions();
                var skip = overlayActions(/skip recap|skip intro/i)[0];
                if (skip && !skip.__cinejoyAutoSkipped) {
                  skip.__cinejoyAutoSkipped = true;
                  activate(skip);
                }
              }, 500);

              window.__cinejoyTvCommand = function (cmd) {
                var v = video();
                if (cmd === 'toggle') toggle();
                else if (cmd === 'play') {
                  if (v && v.paused) v.play();
                  show();
                }
                else if (cmd === 'pause') {
                  if (v && !v.paused) v.pause();
                  show();
                }
                else if (cmd === 'back') seek(-10);
                else if (cmd === 'fwd') seek(10);
                else if (cmd === 'next') {
                  var next = overlayActions(/next episode|next ep/i)[0];
                  if (next) activate(next); else seek(10);
                }
                else if (cmd === 'overlay') {
                  var action = overlayAction();
                  if (action) activate(action);
                }
                else if (cmd === 'focusnext') moveFocus('down');
                else if (cmd === 'focusprev') moveFocus('up');
                else if (cmd === 'show') show();
              };

              // Called by MediaSession.Callback.onSeekTo (milliseconds).
              window.__cinejoyTvSeekTo = function (ms) {
                var v = video();
                if (!v) return;
                v.currentTime = Math.max(0, Math.min(
                    v.duration || Number.MAX_VALUE, ms / 1000));
                show();
              };

              document.addEventListener('keydown', function (e) {
                if (e.repeat || e.key === 'Escape' || e.key === 'Backspace') return;

                var active = document.activeElement;
                var onControl = active && (
                    /^(BUTTON|INPUT|A|SELECT|TEXTAREA)$/.test(active.tagName)
                    || active.getAttribute('role') === 'button'
                    || active.isContentEditable);
                var v = video();

                if ((e.key === 'Enter' || e.key === ' ') && onControl) {
                  e.preventDefault();
                  e.stopPropagation();
                  activate(active);
                  return;
                }

                // While a skip/next overlay is visible, OK activates it directly.
                var action = (e.key === 'Enter' || e.key === ' ') ? overlayAction() : null;
                if (v && !onControl && action) {
                  e.preventDefault();
                  e.stopPropagation();
                  activate(action);
                  return;
                }

                // OK / play-pause controls playback whenever no on-screen control has focus.
                if (v && !onControl && (e.key === 'Enter' || e.key === ' '
                        || e.key === 'MediaPlayPause' || e.key === 'MediaPlay'
                        || e.key === 'MediaPause')) {
                  toggle();
                  e.preventDefault();
                  e.stopPropagation();
                  return;
                }

                // Seeking is consistent whether the controls are visible or hidden.
                if (v && !onControl && e.key === 'ArrowLeft') {
                  seek(-10); e.preventDefault(); e.stopPropagation(); return;
                }
                if (v && !onControl && e.key === 'ArrowRight') {
                  seek(10); e.preventDefault(); e.stopPropagation(); return;
                }

                var now = Date.now();
                if (now - (window.__lastTvKey || 0) < 250) return;
                window.__lastTvKey = now;
                show();
              }, true);

              document.addEventListener('click', show, true);
              document.addEventListener('pointerdown', show, true);
              document.addEventListener('touchstart', show, true);

              document.addEventListener('play', function (e) {
                if (e.target && e.target.tagName === 'VIDEO') {
                  watchVideo(e.target);
                  show();
                  reportState();
                }
              }, true);

              document.addEventListener('pause', function (e) {
                if (e.target && e.target.tagName === 'VIDEO') {
                  clearTimer();
                  apply(false);
                  reportState();
                }
              }, true);
            })();
"""#
