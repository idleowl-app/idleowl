// Draws a Studio Display with agents at work on its screen. The scene and the demo each have one.

const clamp = (value, low = 0, high = 1) => Math.min(high, Math.max(low, value));
const lerp = (from, to, amount) => from + (to - from) * amount;
/** 0 before `from`, 1 after `to`, and eased in between. */
const ramp = (time, from, to) => {
  const t = clamp((time - from) / (to - from));
  return t * t * (3 - 2 * t);
};
const prefersReducedMotion = matchMedia("(prefers-reduced-motion: reduce)");

/** One turn of the log. It ends as it began, so that it can go round. */
const LOG_SECONDS = 30;
const LOG = [
  "Reading the parser and its tests.",
  "*Read|src/parser.ts",
  "*Read|test/parser.test.ts",
  "The header check runs twice.",
  "*Edit|src/parser.ts|+18|−31",
  "*Run|npm test",
  " 142 passed, 1 failed",
  "An empty header isn’t handled.",
  "*Edit|src/header.ts|+4|−1",
  "*Run|npm test",
  " 143 passed",
  "Next, the callers.",
  "*Search|parseHeader(",
  " 6 files",
  "*Edit|src/import.ts|+9|−14",
  "*Edit|src/export.ts|+7|−12",
  "*Run|npm run lint",
  " No problems",
  "*Edit|docs/parser.md|+22|−8",
  "All in place. One more look.",
];

const AGENTS = [
  { name: "Refactor parser", finished: "Done" },
  { name: "Update the docs", finished: "Needs review" },
  { name: "Speed up tests", finished: "Done" },
];

/** Where the big badge goes: it moves about, as the app's does. In parts of the room there is. */
const BADGE_PLACES = [[0.16, 0.42], [0.8, 0.2], [0.5, 0.75], [0.95, 0.6], [0.05, 0.1], [0.62, 0.35]];
const BADGE_SIZE = 196;

function logLine(line) {
  if (line.startsWith("*")) {
    const [verb, what, added = "", removed = ""] = line.slice(1).split("|");
    return `<tspan fill="#f2a51f">●</tspan><tspan dx="6" fill="#f5e6cb" font-weight="600">${verb}</tspan>`
      + `<tspan dx="7" fill="#c9b8a4">${what}</tspan>`
      + `<tspan dx="8" fill="#8fbf8a">${added}</tspan><tspan dx="5" fill="#e08a75">${removed}</tspan>`;
  }
  return line.startsWith(" ")
    ? `<tspan dx="14" fill="#97877a">${line.trim()}</tspan>`
    : `<tspan fill="#f5e6cb">${line}</tspan>`;
}

function dockIcons() {
  const glyphs = [
    ["#d9e6ee", `<circle cx="12" cy="12" r="6" fill="#47708f"/>`],
    ["#f6f0e4", `<path d="M7 8h10M7 12h10M7 16h6" stroke="#b9a68c" stroke-width="1.8" stroke-linecap="round"/>`],
    ["#7aa68a", `<path d="M6 16l4-6 3 4 2-3 3 5z" fill="#f3f7ee"/>`],
    ["#e8b65a", `<rect x="7" y="7" width="10" height="10" rx="2" fill="#fff6df"/>`],
    ["#c9705a", `<path d="M9.5 7.5v9l7-4.5z" fill="#fff1e8"/>`],
    ["#5f7f9c", `<path d="M6.5 8.5h11v7h-11zl5.5 4 5.5-4" fill="none" stroke="#eef5fa" stroke-width="1.6" stroke-linejoin="round"/>`],
    ["#8c8480", `<circle cx="12" cy="12" r="4.5" fill="none" stroke="#f3efec" stroke-width="2.4"/>`],
    ["#2b211d", `<path d="M7 8.5l3.5 3.5L7 15.5M12.5 16h5" fill="none" stroke="#f2a51f" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>`],
  ];
  return glyphs.map(([fill, glyph], index) =>
    `<g transform="translate(${204 + index * 30} 322)"><rect width="24" height="24" rx="6" fill="${fill}"/>${glyph}</g>`
  ).join("");
}

/**
 * Fills `parent`, an SVG group, with a drawing 664 wide and 500 high. The screen is 640 by 360, at 12, 12.
 * `id` keeps the names of its gradients apart from another display's.
 */
function createDisplay(parent, id) {
  const rows = 11;
  parent.innerHTML = `
    <defs>
      <linearGradient id="${id}-stand" x1="0" y1="0" x2="0" y2="1">
        <stop stop-color="#8d8b8a"/><stop offset=".35" stop-color="#c9c7c5"/><stop offset="1" stop-color="#dcdad8"/>
      </linearGradient>
      <linearGradient id="${id}-mac" x1="0" y1="0" x2="0" y2="1">
        <stop stop-color="#d9d7d5"/><stop offset="1" stop-color="#b3b0ae"/>
      </linearGradient>
      <linearGradient id="${id}-badge" x1="0" y1="0" x2="0" y2="1">
        <stop stop-color="#ff4f45"/><stop offset="1" stop-color="#f52129"/>
      </linearGradient>
      <clipPath id="${id}-screen"><rect x="12" y="12" width="640" height="360" rx="3"/></clipPath>
      <clipPath id="${id}-log"><rect x="200" y="70" width="372" height="212"/></clipPath>
    </defs>

    <path d="M232 380H432V494H232Z" fill="url(#${id}-stand)"/>
    <path d="M232 380H432V398H232Z" fill="#000" opacity=".28"/>
    <rect x="226" y="491" width="212" height="9" rx="3" fill="#e6e4e2"/>
    <rect x="226" y="497" width="212" height="3" rx="1.5" fill="#a5a2a0"/>

    <rect x="450" y="402" width="200" height="94" rx="17" fill="url(#${id}-mac)"/>
    <rect x="450.5" y="402.5" width="199" height="93" rx="16.5" fill="none" stroke="#fff" stroke-opacity=".35"/>
    <rect x="462" y="495" width="176" height="5" fill="#4d4a48"/>
    <rect x="474" y="463" width="7" height="16" rx="3.5" fill="#3b3836"/>
    <rect x="490" y="463" width="7" height="16" rx="3.5" fill="#3b3836"/>
    <rect x="508" y="469" width="34" height="4" rx="2" fill="#3b3836"/>
    <circle cx="629" cy="471" r="2.2" fill="#fffbe9"/>

    <rect width="664" height="384" rx="13" fill="#b9b7b5"/>
    <rect x="1.5" y="1.5" width="661" height="381" rx="11.5" fill="#0d0b0b"/>
    <g clip-path="url(#${id}-screen)">
      <g transform="translate(12 12)">
        <image href="images/wallpaper.svg" width="640" height="360"/>

        <rect width="640" height="15" fill="#fff" opacity=".2"/>
        <g font-size="8.5" fill="#221813">
          <text x="12" y="10.8" font-weight="700">Agents</text>
          <text x="50" y="10.8">File</text><text x="73" y="10.8">Edit</text>
          <text x="97" y="10.8">View</text><text x="124" y="10.8">Window</text>
          <text data-part="clock" x="628" y="10.8" text-anchor="end"></text>
        </g>
        <svg data-part="owl" x="567" y="2" width="11.5" height="11.5" viewBox="0 0 18 18" color="#221813"><use href="#owl-on"/></svg>

        <rect x="42" y="31" width="556" height="270" rx="11" fill="#000" opacity=".2"/>
        <rect x="42" y="28" width="556" height="270" rx="10" fill="#241a16"/>
        <path d="M52 28H190V298H52A10 10 0 0 1 42 288V38A10 10 0 0 1 52 28Z" fill="#33261f"/>
        <g transform="translate(56 42)">
          <circle r="4" fill="#ee6a5f"/><circle cx="13" r="4" fill="#f5bd4f"/><circle cx="26" r="4" fill="#61c454"/>
        </g>
        <text x="54" y="72" font-size="10" fill="#a58f7d">Agents</text>
        ${AGENTS.map((agent, index) => `
          <g transform="translate(48 ${82 + index * 44})">
            <rect width="136" height="38" rx="7" fill="#f5e6cb" opacity="${index === 0 ? 0.1 : 0}"/>
            <g data-part="spinner" fill="none" stroke-width="1.8" stroke-linecap="round">
              <circle cx="14" cy="19" r="4.8" stroke="#6d584b"/><path d="M14 14.2A4.8 4.8 0 0 1 18.8 19" stroke="#f2a51f"/>
            </g>
            <g data-part="check">
              <circle cx="14" cy="19" r="6" fill="${index === 1 ? "#f2a51f" : "#79ab7c"}"/>
              ${index === 1
                ? `<path d="M14 15.8v3.6M14 22v.1" stroke="#241a16" stroke-width="1.7" stroke-linecap="round"/>`
                : `<path d="M11.4 19.2l1.9 1.9 3.4-3.9" fill="none" stroke="#241a16" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>`}
            </g>
            <text x="28" y="16.5" font-size="11" font-weight="600" fill="#f5e6cb">${agent.name}</text>
            <text data-part="status" x="28" y="29" font-size="9.5" fill="#b7a18e"></text>
          </g>`).join("")}

        <text x="206" y="50" font-size="12.5" font-weight="600" fill="#f5e6cb">Refactor parser</text>
        <path d="M190 62H598" stroke="#f5e6cb" stroke-opacity=".1"/>
        <g clip-path="url(#${id}-log)" transform="translate(6 0)">
          <g data-part="log" class="mono" font-size="10.5">
            ${Array.from({ length: rows }, (_, row) => `<text data-part="line" x="202" y="${86 + row * 20}"></text>`).join("")}
          </g>
        </g>

        <rect x="196" y="315" width="248" height="38" rx="12" fill="#fff" opacity=".3"/>
        ${dockIcons()}
        <g data-part="dock-badge">
          <circle cx="436" cy="323" r="7" fill="#f52129"/>
          <text data-part="dock-count" x="436" y="326.3" font-size="9.5" font-weight="600" fill="#fff" text-anchor="middle"></text>
        </g>

        <g data-part="badge">
          <circle cy="5" r="${BADGE_SIZE / 2 + 3}" fill="#000" opacity=".18"/>
          <circle r="${BADGE_SIZE / 2}" fill="url(#${id}-badge)" stroke="#fff" stroke-opacity=".2" stroke-width="1.6"/>
          <text data-part="count" class="system" y="${BADGE_SIZE * 0.2}" font-size="${BADGE_SIZE * 0.56}" fill="#fff" text-anchor="middle"></text>
        </g>

        <rect data-part="shade" width="640" height="360" fill="#000"/>
      </g>
    </g>`;

  const all = (name) => [...parent.querySelectorAll(`[data-part="${name}"]`)];
  const part = (name) => parent.querySelector(`[data-part="${name}"]`);
  const [clock, owlIcon, log, shade, badge, count, dockBadge, dockCount] =
    ["clock", "owl", "log", "shade", "badge", "count", "dock-badge", "dock-count"].map(part);
  const owlUse = owlIcon.firstElementChild;
  const lines = all("line"), spinners = all("spinner"), checks = all("check"), statuses = all("status");
  let firstLine = null;

  const setText = (element, text) => {
    if (element.textContent !== text) element.textContent = text;
  };

  return {
    /**
     * `seconds` moves the log, `finished` is how many agents have something to say, which is what
     * the Dock shows, and `badge` is how much of the big badge there is, from 0 to 1.
     * `owl` is "on" or "off", or null once Idleowl has quit.
     */
    render({ seconds, finished, brightness, badge: badgeAmount, place, time, owl = "on" }) {
      const position = ((seconds / LOG_SECONDS) % 1) * LOG.length;
      const line = Math.floor(position);
      if (line !== firstLine) {
        firstLine = line;
        lines.forEach((element, row) => { element.innerHTML = logLine(LOG[(line + row) % LOG.length]); });
      }
      log.setAttribute("transform", `translate(0 ${-20 * ramp(position - line, 0.7, 1)})`);

      AGENTS.forEach((agent, index) => {
        const isFinished = index < finished;
        spinners[index].style.display = isFinished ? "none" : "";
        spinners[index].setAttribute("transform", `rotate(${(seconds * 240) % 360} 14 19)`);
        checks[index].style.display = isFinished ? "" : "none";
        setText(statuses[index], isFinished ? agent.finished : "Working");
      });

      dockBadge.style.display = finished > 0 ? "" : "none";
      setText(dockCount, String(finished));
      setText(clock, time);
      owlIcon.style.display = owl === null ? "none" : "";
      if (owl !== null && owlUse.getAttribute("href") !== `#owl-${owl}`) owlUse.setAttribute("href", `#owl-${owl}`);

      badge.style.display = badgeAmount > 0 && finished > 0 ? "" : "none";
      badge.setAttribute("opacity", badgeAmount);
      const [x, y] = BADGE_PLACES[place % BADGE_PLACES.length];
      const margin = BADGE_SIZE / 2 + 10;
      badge.setAttribute("transform",
        `translate(${lerp(margin, 640 - margin, x)} ${lerp(margin, 360 - margin, y)}) scale(${lerp(0.94, 1, badgeAmount)})`);
      setText(count, String(finished));

      shade.setAttribute("opacity", ((1 - brightness) * 0.96).toFixed(3));
    },
  };
}
