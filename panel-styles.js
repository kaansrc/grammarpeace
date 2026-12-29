// Styles for the button, panel and toast. They live in a shadow root, so page styles can't break them
// and they can't leak into the page.
var GP_STYLES = `
:host { all: initial; }
* { box-sizing: border-box; margin: 0; font-family: inherit; }
[hidden] { display: none !important; }

.gp {
  --bg: #ffffff; --bg-soft: #f5f5f5; --bg-strong: #e8e8e8;
  --text: #0a0a0a; --text-soft: #5c5c5c; --border: #dcdcdc;
  --accent: #0a0a0a; --on-accent: #ffffff;
  --add: #15803d; --add-bg: #dcfce7; --remove: #b91c1c; --remove-bg: #fee2e2;
  --shadow: 0 12px 40px rgba(0, 0, 0, 0.18), 0 2px 8px rgba(0, 0, 0, 0.08);
  font: 14px/1.5 -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;
  color: var(--text);
  -webkit-font-smoothing: antialiased;
}
.gp.dark {
  --bg: #161616; --bg-soft: #222222; --bg-strong: #333333;
  --text: #f5f5f5; --text-soft: #a8a8a8; --border: #3a3a3a;
  --accent: #ffffff; --on-accent: #0a0a0a;
  --add: #86efac; --add-bg: #14391f; --remove: #fca5a5; --remove-bg: #451a1a;
  --shadow: 0 12px 40px rgba(0, 0, 0, 0.6), 0 2px 8px rgba(0, 0, 0, 0.4);
}

button, select { font-size: 13px; color: inherit; cursor: pointer; }
button { border: 0; background: none; }
button:disabled { opacity: 0.45; cursor: default; }
:focus-visible { outline: 2px solid #3b82f6; outline-offset: 1px; }

.trigger {
  position: fixed; z-index: 2147483647; width: 32px; height: 32px; padding: 0;
  display: grid; place-items: center; border-radius: 50%; font-size: 17px; line-height: 1;
  background: var(--bg); border: 1px solid var(--border); box-shadow: var(--shadow);
  animation: pop 0.12s ease-out;
}
.trigger:hover { transform: scale(1.08); }

.panel {
  position: fixed; z-index: 2147483647; width: min(440px, calc(100vw - 16px)); max-height: calc(100vh - 16px);
  display: flex; flex-direction: column; overflow: hidden; outline: none;
  background: var(--bg); border: 1px solid var(--border); border-radius: 16px; box-shadow: var(--shadow);
  animation: pop 0.14s ease-out;
}
header { display: flex; align-items: center; gap: 8px; padding: 10px 10px 6px 16px; }
header strong { font-size: 14px; font-weight: 650; }
header .count { flex: 1; color: var(--text-soft); font-size: 12px; }
.icon { width: 30px; height: 30px; display: grid; place-items: center; border-radius: 8px; color: var(--text-soft); font-size: 17px; }
.icon:hover { background: var(--bg-soft); color: var(--text); }

.tabs { display: flex; gap: 2px; padding: 0 10px 8px; border-bottom: 1px solid var(--border); overflow-x: auto; scrollbar-width: none; }
.tab { padding: 5px 10px; border-radius: 8px; font-weight: 550; color: var(--text-soft); white-space: nowrap; }
.tab:hover { background: var(--bg-soft); }
.tab[aria-selected="true"] { background: var(--accent); color: var(--on-accent); }

.options { display: flex; flex-wrap: wrap; align-items: center; gap: 6px; padding: 10px 16px 0; font-size: 13px; color: var(--text-soft); }
select {
  padding: 5px 26px 5px 10px; border: 1px solid var(--border); border-radius: 8px; appearance: none; max-width: 150px;
  background: var(--bg) url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='10' height='10' viewBox='0 0 12 12'%3E%3Cpath fill='%23888' d='M6 9 1 3h10z'/%3E%3C/svg%3E") no-repeat right 9px center;
  color: var(--text);
}
option { background: var(--bg); color: var(--text); }
.chip { padding: 5px 10px; border: 1px solid var(--border); border-radius: 99px; color: var(--text); }
.chip:hover { background: var(--bg-soft); }
.chip[aria-pressed="true"] { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }

.body { padding: 12px 16px; overflow-y: auto; min-height: 60px; overscroll-behavior: contain; }
.result { white-space: pre-wrap; overflow-wrap: anywhere; font-size: 15px; line-height: 1.6; }
ins { color: var(--add); background: var(--add-bg); text-decoration: none; border-radius: 3px; padding: 1px 2px; }
del { color: var(--remove); background: var(--remove-bg); border-radius: 3px; padding: 1px 2px; }
.note { color: var(--text-soft); }
.good { color: var(--add); font-weight: 550; }
.error { color: var(--remove); }
.loading { display: flex; align-items: center; gap: 10px; color: var(--text-soft); }
.spinner { width: 16px; height: 16px; border: 2px solid var(--border); border-top-color: var(--text); border-radius: 50%; animation: spin 0.7s linear infinite; flex: none; }

.extra { margin-top: 12px; padding-top: 12px; border-top: 1px solid var(--border); }
.extra ul { padding-left: 18px; }
.extra li { margin-bottom: 6px; }
.card { padding: 10px 12px; margin-bottom: 8px; border: 1px solid var(--border); border-radius: 10px; }
.card p { white-space: pre-wrap; overflow-wrap: anywhere; }
.card .old { color: var(--text-soft); font-size: 13px; }
.card .clamp { display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden; }
.row { display: flex; align-items: center; gap: 6px; flex-wrap: wrap; }
.row.between { justify-content: space-between; margin-bottom: 8px; }
.title { font-weight: 600; margin-bottom: 8px; }
.stats { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; margin-bottom: 16px; }
.stats div { padding: 8px; border-radius: 10px; background: var(--bg-soft); text-align: center; font-size: 12px; color: var(--text-soft); }
.stats b { display: block; font-size: 16px; color: var(--text); }

footer { display: flex; align-items: center; gap: 6px; padding: 10px 12px; border-top: 1px solid var(--border); }
footer .space { flex: 1; }
.btn { padding: 7px 13px; white-space: nowrap; flex: none; border-radius: 99px; font-weight: 550; background: var(--bg-soft); }
.btn:hover:not(:disabled) { background: var(--bg-strong); }
.btn.primary { background: var(--accent); color: var(--on-accent); }
.btn.primary:hover:not(:disabled) { background: var(--accent); opacity: 0.85; }
.btn.small { padding: 4px 10px; font-size: 12px; }
.btn.quiet { background: none; color: var(--text-soft); padding: 7px 8px; }

.toast {
  position: fixed; z-index: 2147483647; left: 50%; bottom: 24px; transform: translateX(-50%);
  display: flex; align-items: center; gap: 12px; max-width: min(440px, calc(100vw - 24px)); padding: 10px 16px;
  background: var(--accent); color: var(--on-accent); border-radius: 12px; box-shadow: var(--shadow);
}
.toast button { font-weight: 650; text-decoration: underline; flex: none; }

@keyframes pop { from { opacity: 0; transform: scale(0.96); } }
@keyframes spin { to { transform: rotate(360deg); } }
@media (prefers-reduced-motion: reduce) { .trigger, .panel { animation: none; } .spinner { animation-duration: 2s; } }
`;
