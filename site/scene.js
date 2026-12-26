// The scene at the top: somebody leaves their desk, the display dims, their agents finish one by
// one, and they come back. Everything in it follows from one number, the seconds into the scene.

const scene = (() => {
  const LENGTH = LOG_SECONDS;
  /** Shown instead of the scene in motion if the visitor prefers less of it. */
  const STILL = 20.6;

  const T = {
    stand: 5, leave: 6, gone: 9.8,
    clock: 9, dim: 12, badges: [14, 16.8, 19.6],
    enter: 22, arrive: 25, seated: 26.2, touch: 26.8,
  };

  const CAPTIONS = [
    [0, "Idleowl is on: the owl in the menu bar has its eyes open."],
    [T.stand, "You step away. Your agents carry on."],
    [T.clock + 0.6, "Ten minutes go by without input."],
    [T.dim, "The display dims, and the Mac stays awake."],
    [T.badges[0], "An agent is done. You can tell from across the room."],
    [T.badges[1], "Another one would like a review."],
    [T.badges[2], "Three notifications are waiting."],
    [T.enter + 0.4, "You come back."],
    [T.touch, "Touch the mouse, and everything is as it was."],
  ];

  const svg = document.querySelector("#scene");
  const caption = document.querySelector("#scene-caption");
  const button = document.querySelector("#scene-button");

  // The desk's surface is at 668. The display's drawing is 500 high, and its middle is at 1060.
  svg.innerHTML = `
    <defs>
      <radialGradient id="glow">
        <stop stop-color="#ffd9a0" stop-opacity=".62"/>
        <stop offset=".5" stop-color="#f0a860" stop-opacity=".22"/>
        <stop offset="1" stop-color="#f0a860" stop-opacity="0"/>
      </radialGradient>
      <linearGradient id="desk" x1="0" y1="0" x2="0" y2="1">
        <stop stop-color="#b98153"/><stop offset="1" stop-color="#93603b"/>
      </linearGradient>
      <linearGradient id="chair" x1="0" y1="0" x2="0" y2="1">
        <stop stop-color="#43332c"/><stop offset="1" stop-color="#2b1f1a"/>
      </linearGradient>
      <linearGradient id="sweater" x1="0" y1="0" x2="0" y2="1">
        <stop stop-color="#6f9a95"/><stop offset="1" stop-color="#4d7471"/>
      </linearGradient>
    </defs>

    <ellipse cx="1060" cy="375" rx="690" ry="520" fill="url(#glow)"/>

    <g transform="translate(1500 250)">
      <circle cx="4" cy="8" r="62" fill="#2e1a11" opacity=".3"/>
      <circle r="60" fill="#2e1a11"/><circle r="53" fill="#f5e6cb"/>
      <path d="M0-45V-39M0 45V39M-45 0H-39M45 0H39" stroke="#7a4e36" stroke-width="4" stroke-linecap="round"/>
      <path data-part="hour" d="M0 4V-23" stroke="#2e1a11" stroke-width="6" stroke-linecap="round"/>
      <path data-part="minute" d="M0 6V-37" stroke="#2e1a11" stroke-width="4" stroke-linecap="round"/>
      <circle r="5" fill="#f07f2e"/>
    </g>

    <rect x="640" y="690" width="1000" height="220" fill="#2e1a11" opacity=".34"/>
    <rect x="690" y="684" width="26" height="230" fill="#7d5030"/>
    <rect x="620" y="664" width="1020" height="24" rx="5" fill="url(#desk)"/>
    <rect x="622" y="664" width="1016" height="3" rx="1.5" fill="#e2b182" opacity=".7"/>

    <g transform="translate(668 664)">
      <path d="M44-38h10a13 13 0 0 1 0 26H44" fill="none" stroke="#d9c39f" stroke-width="7"/>
      <path d="M0-50H46V-10A10 10 0 0 1 36 0H10A10 10 0 0 1 0-10Z" fill="#f5e6cb"/>
      <path d="M33-50H46V-10A10 10 0 0 1 36 0H27Q33-4 33-14Z" fill="#d9c39f"/>
    </g>

    <g transform="translate(1448 664)">
      <path d="M8-92C8-122 26-132 52-132S96-122 96-92V-34C96-10 80 0 52 0S8-10 8-34Z" fill="#99694c"/>
      <path d="M24-30a9 9 0 0 0 18 0 9 9 0 0 0 18 0 9 9 0 0 0 18 0M33-15a9 9 0 0 0 18 0 9 9 0 0 0 18 0" fill="none" stroke="#c4946f" stroke-width="3.5" stroke-linecap="round"/>
      <circle cx="31" cy="-78" r="21" fill="#f5e6cb"/><circle cx="73" cy="-78" r="21" fill="#f5e6cb"/>
      <g data-part="eyes">
        <circle cx="31" cy="-78" r="14.5" fill="#f2a51f"/><circle cx="73" cy="-78" r="14.5" fill="#f2a51f"/>
        <circle data-part="pupil" cx="31" cy="-78" r="8" fill="#1d120c"/><circle data-part="pupil" cx="73" cy="-78" r="8" fill="#1d120c"/>
      </g>
      <path d="M8-104C10-124 26-132 52-132S94-124 96-104C76-106 60-96 52-76 44-96 28-106 8-104Z" fill="#2e1a11"/>
      <path d="M52-81C58-74 58-66 52-57 46-66 46-74 52-81Z" fill="#f07f2e"/>
    </g>

    <g data-part="display" transform="translate(728 182) scale(1 .966)"></g>
    <rect x="926" y="657" width="216" height="8" rx="3" fill="#efe9e2"/>
    <rect data-part="mouse" x="1226" y="653" width="40" height="12" rx="6" fill="#efe9e2"/>

    <g data-part="person" stroke-linecap="round" stroke-linejoin="round">
      <path data-part="far-leg" fill="none" stroke="#272c3b" stroke-width="88"/>
      <path data-part="far-arm" fill="none" stroke-width="52"/>
      <ellipse data-part="far-hand" rx="23" fill="#d79f7e"/>
      <path data-part="hidden-arm" fill="none" stroke-width="52"/>
      <ellipse data-part="hidden-hand" rx="23" fill="#ecbd9c"/>
      <path data-part="near-leg" fill="none" stroke="#343b4e" stroke-width="90"/>
      <path data-part="neck" fill="none" stroke="#d79f7e" stroke-width="46"/>
      <path data-part="torso" fill="url(#sweater)"/>
      <g data-part="head">
        <ellipse data-part="nose" cy="10" rx="11" ry="8" fill="#ecbd9c"/>
        <ellipse data-part="skull" cy="-14" ry="54" fill="#ecbd9c"/>
        <ellipse data-part="face" rx="45" ry="58" fill="#ecbd9c"/>
        <path data-part="hair" fill="#ecc655" stroke="#ecc655" stroke-width="5"/>
        <ellipse data-part="far-ear" cy="8" rx="9" ry="14" fill="#d79f7e"/>
        <ellipse data-part="near-ear" cy="8" rx="9" ry="14" fill="#d79f7e"/>
        <ellipse data-part="eye" cy="0" rx="3.6" ry="5" fill="#2a1710"/>
        <path data-part="brow" fill="none" stroke="#b98a35" stroke-width="5"/>
        <path data-part="mouth" fill="none" stroke="#a4634a" stroke-width="3.5"/>
      </g>
      <path data-part="near-arm" fill="none" stroke-width="54"/>
      <ellipse data-part="near-hand" rx="23" fill="#f1c8aa"/>
    </g>

    <g data-part="chair">
      <rect x="-150" y="868" width="300" height="80" rx="26" fill="#241a16"/>
      <path d="M-172 806H-140M172 806H140" stroke="#1e1512" stroke-width="22" stroke-linecap="round"/>
      <rect x="-142" y="704" width="284" height="184" rx="44" fill="url(#chair)"/>
      <rect x="-142" y="704" width="284" height="184" rx="44" fill="none" stroke="#6b5044" stroke-width="3"/>
      <rect x="-116" y="728" width="232" height="136" rx="28" fill="#54413a" opacity=".55"/>
    </g>`;

  const part = (name) => svg.querySelector(`[data-part="${name}"]`);
  const parts = new Proxy({}, { get: (cache, name) => cache[name] ??= part(name) });
  const pupils = svg.querySelectorAll('[data-part="pupil"]');
  const display = createDisplay(parts.display, "scene");

  const set = (element, attributes) => {
    for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value);
  };
  const show = (element, isShown) => { element.style.display = isShown ? "" : "none"; };
  const mix = (from, to, amount) => from.map((value, index) => lerp(value, to[index], amount));

  /** Two joints down from `start`, at angles from straight down: a leg, or an arm. */
  const limb = ([x, y], upper, lower, upperAngle, lowerAngle) => {
    const joint = [x + Math.sin(upperAngle) * upper, y + Math.cos(upperAngle) * upper];
    return [joint, [joint[0] + Math.sin(lowerAngle) * lower, joint[1] + Math.cos(lowerAngle) * lower]];
  };
  const line = (...points) => "M" + points.map((point) => point.map((n) => n.toFixed(1)).join(" ")).join("L");

  /** The outline of the hair around the middle of the head, from the front over its spikes to the neck. */
  const HAIR = {
    behind: [[48, 14], [66, -14], [54, -30], [68, -58], [42, -56], [38, -90], [15, -68], [2, -99], [-14, -68],
      [-37, -90], [-42, -56], [-68, -58], [-54, -30], [-66, -14], [-48, 14], [-30, 40], [-15, 34], [-3, 43],
      [8, 34], [21, 43], [34, 34], [43, 24]],
    beside: [[38, -28], [60, -58], [35, -55], [43, -88], [16, -66], [13, -99], [-8, -70], [-21, -97], [-30, -62],
      [-54, -81], [-50, -44], [-77, -49], [-60, -20], [-76, -8], [-56, 12], [-44, 38], [-24, 30], [-18, 10],
      [-8, -8], [5, 2], [12, -16], [26, -25]],
  };

  function drawPerson(t) {
    const isAway = t > T.gone && t < T.enter;
    show(parts.person, !isAway);
    if (isAway) return;

    const isReturning = t >= T.enter;
    const up = isReturning ? 1 - ramp(t, T.arrive, T.seated) : ramp(t, T.stand, T.leave + 0.2);
    // Which way they face: 0 is the display, 1 right and -1 left.
    const turn = isReturning ? ramp(t, T.arrive - 0.5, T.arrive + 0.3) - 1 : ramp(t, T.leave - 0.2, T.leave + 0.6);
    const walking = isReturning ? 1 - ramp(t, T.arrive - 0.8, T.arrive) : ramp(t, T.leave + 0.1, T.leave + 0.7);

    // At an even pace, but for the first and the last step.
    const away = isReturning ? T.arrive - t : t - T.leave;
    const distance = away <= 0 ? 0 : 225 * (away - 0.7 * (1 - Math.exp(-away / 0.7)));
    const x = 1060 + distance;
    const stride = Math.sin((distance / 165) * Math.PI);
    const bob = (1 - stride * stride) * 9 * walking;

    const facing = Math.sin((turn * Math.PI) / 2);
    const side = Math.sign(facing) || 1;
    const profile = Math.abs(facing);
    const front = Math.cos((turn * Math.PI) / 2);

    const dip = Math.sin(clamp(up) * Math.PI);
    const shoulderY = lerp(646, 352, up) - bob + dip * 10;
    const hipY = lerp(980, 690, up) - bob;
    const lean = facing * (10 + 8 * walking);
    const shoulders = lerp(68, 130, front), waist = lerp(56, 94, front), hips = lerp(62, 100, front);
    const top = x + lean;

    set(parts.torso, { d: `M${top - 24} ${shoulderY - 26}`
      + `C${top - shoulders * 0.6} ${shoulderY - 18} ${top - shoulders} ${shoulderY - 8} ${top - shoulders} ${shoulderY + 48}`
      + `C${top - shoulders} ${shoulderY + 150} ${x - waist} ${shoulderY + 160} ${x - waist} ${shoulderY + 220}`
      + `C${x - waist} ${hipY - 50} ${x - hips} ${hipY - 30} ${x - hips} ${hipY + 26}`
      + `Q${x} ${hipY + 44} ${x + hips} ${hipY + 26}`
      + `C${x + hips} ${hipY - 30} ${x + waist} ${hipY - 50} ${x + waist} ${shoulderY + 220}`
      + `C${x + waist} ${shoulderY + 160} ${top + shoulders} ${shoulderY + 150} ${top + shoulders} ${shoulderY + 48}`
      + `C${top + shoulders} ${shoulderY - 8} ${top + shoulders * 0.6} ${shoulderY - 18} ${top + 24} ${shoulderY - 26}Z` });

    // Hands at work: the left one types, the right one moves the mouse now and then.
    const typing = (1 - up) * (0.5 + 0.5 * Math.sin(t * 1.3));
    const nudge = (1 - up) * 14 * (Math.sin(t * 0.9) + Math.sin(t * 2.3) * 0.4);
    set(parts.mouse, { x: 1226 + nudge });
    const reach = ramp(up, 0, 0.6);
    const swing = stride * 0.5 * walking * side;
    const arm = (which) => {
      const shoulder = [top + which * (shoulders - 24) * front, shoulderY + 26];
      const [elbow, hand] = limb(shoulder, 140, 118,
        which * 0.1 * front + swing * which * side, which * 0.04 * front + swing * which * side + facing * 0.32);
      const atWork = which > 0
        ? [[top + 168, 756], [1246 + nudge, 686]]
        : [[top - 152 - typing * 3, 752 + typing * 4], [top - 72, 668 + Math.sin(t * 17) * 3 * typing]];
      return [shoulder, mix(atWork[0], elbow, reach), mix(atWork[1], hand, reach)];
    };
    // From behind, both sleeves are as light as each other.
    const draw = (name, [shoulder, elbow, hand], sleeve) => {
      const color = mix([90, 132, 129], sleeve, profile).map(Math.round);
      set(parts[`${name}-arm`], { d: line(shoulder, elbow, hand), stroke: `rgb(${color})` });
      set(parts[`${name}-hand`], { cx: hand[0], cy: hand[1] + lerp(-29, 0, reach), ry: lerp(13, 23, reach) });
    };
    draw("far", arm(-side), [69, 105, 106]);
    // The near arm is in front of the body only once they've turned.
    const nearArm = arm(side);
    const isInFront = profile > 0.35;
    draw("near", nearArm, [127, 169, 163]);
    draw("hidden", nearArm, [127, 169, 163]);
    for (const name of ["arm", "hand"]) {
      show(parts[`near-${name}`], isInFront);
      show(parts[`hidden-${name}`], !isInFront);
    }

    const legs = (which) => {
      const hip = [x + which * 48 * front, hipY + 10];
      const angle = -which * side * stride * 0.42 * walking * side;
      const bend = 0.12 + 0.3 * Math.max(0, -angle * side);
      return line(hip, ...limb(hip, 225, 225, angle, angle - side * bend * walking));
    };
    set(parts["far-leg"], { d: legs(-side) });
    set(parts["near-leg"], { d: legs(side) });

    const headX = top + facing * 12;
    const headY = shoulderY - 108 + (1 - up) * Math.sin(t * 0.8) * 2;
    set(parts.neck, { d: line([top, shoulderY - 6], [headX - facing * 6, headY + 34]) });
    const tilt = (1 - up) * Math.sin(t * 0.55) * 2.5 + facing * 3;
    set(parts.head, { transform: `translate(${headX} ${headY}) rotate(${tilt})` });
    set(parts.face, { cx: facing * 8 });
    set(parts.nose, { cx: facing * 50, opacity: profile });
    const hair = HAIR.behind.map((point, index) => mix(point, HAIR.beside[index], profile));
    set(parts.hair, { d: line(...hair.map(([hairX, hairY]) => [hairX * side, hairY])) + "Z" });
    // An ear on each side from behind, and one in the middle from the side.
    set(parts.skull, { cx: -facing * 8, rx: lerp(47, 48, profile) });
    set(parts["near-ear"], { cx: side * 47 * front ** 1.6 - facing * 8 });
    set(parts["far-ear"], { cx: -side * 47 * front, opacity: front ** 3 });
    const isSeen = ramp(profile, 0.78, 1);
    set(parts.eye, { cx: facing * 37, opacity: isSeen });
    set(parts.brow, { d: `M${facing * 29}-13Q${facing * 37}-18 ${facing * 45}-13`, opacity: isSeen });
    set(parts.mouth, { d: `M${facing * 33} 35Q${facing * 40} 38 ${facing * 47} 34`, opacity: isSeen });
  }

  function render(t) {
    const brightness = lerp(1, 0.3, ramp(t, T.dim, T.dim + 0.7) - ramp(t, T.touch, T.touch + 0.35));

    drawPerson(t);
    const pushed = ramp(t, T.stand, T.leave + 0.3) - ramp(t, T.arrive - 0.1, T.seated);
    parts.chair.setAttribute("transform",
      `translate(${1060 - pushed * 96} ${pushed * 22}) skewY(${pushed * -2}) scale(${1 - pushed * 0.12} 1)`);

    // Ten minutes until it dims, and an hour in all, which puts the long hand back where it was.
    const minutes = 10 * ramp(t, T.clock, T.dim) + 50 * clamp((t - T.dim) / (T.enter + 0.5 - T.dim));
    const now = 18 * 60 + 41 + minutes;
    parts.minute.setAttribute("transform", `rotate(${now * 6})`);
    parts.hour.setAttribute("transform", `rotate(${now / 2})`);
    const whole = Math.floor(now + 1e-6);

    const isBadgeShown = t >= T.badges[0] && t < T.touch + 0.2;
    const finished = t < 28.4 ? T.badges.filter((time) => t >= time).length : 0;
    const place = t < 18.4 ? 0 : t < 23.4 ? 1 : 0;
    const moves = [18.4, 23.4].reduce((least, time) => Math.min(least, Math.abs(t - time) / 0.3), 1);
    display.render({
      seconds: t,
      finished,
      brightness,
      place,
      badge: isBadgeShown
        ? Math.min(ramp(t, T.badges[0], T.badges[0] + 0.4), 1 - ramp(t, T.touch, T.touch + 0.2), ramp(moves, 0, 1))
        : 0,
      time: `${Math.floor(whole / 60) - 12}:${String(whole % 60).padStart(2, "0")} PM`,
    });

    // The owl on the desk blinks, and looks after whoever leaves.
    const blink = Math.min(...[3.2, 11, 17.9, 18.3, 25.6].map((time) => Math.abs(t - time) / 0.09), 1);
    parts.eyes.setAttribute("transform", `translate(0 ${-78 * (1 - blink)}) scale(1 ${Math.max(blink, 0.04)})`);
    const look = 5 * (ramp(t, T.leave, T.gone - 1) - ramp(t, T.arrive - 1.4, T.seated)) - 3;
    pupils.forEach((pupil) => pupil.setAttribute("transform", `translate(${look} 0)`));

    const text = CAPTIONS.findLast(([time]) => t >= time)[1];
    if (caption.textContent !== text) caption.textContent = text;
  }

  let elapsed = 0, last = null, frame = null, isVisible = true;
  let isPlaying = !prefersReducedMotion.matches;

  function tick(now) {
    // A tab in the background gets no frames, and picks up where it was.
    elapsed = (elapsed + Math.min(0.1, (now - (last ?? now)) / 1000)) % LENGTH;
    last = now;
    render(elapsed);
    frame = requestAnimationFrame(tick);
  }

  function update() {
    button.setAttribute("aria-label", isPlaying ? "Pause the animation" : "Play the animation");
    button.dataset.playing = isPlaying;
    const shouldRun = isPlaying && isVisible;
    if (shouldRun && frame === null) {
      last = null;
      frame = requestAnimationFrame(tick);
    } else if (!shouldRun && frame !== null) {
      cancelAnimationFrame(frame);
      frame = null;
    }
  }

  function seek(seconds) {
    elapsed = seconds;
    render(elapsed);
  }

  button.addEventListener("click", () => {
    isPlaying = !isPlaying;
    update();
  });
  prefersReducedMotion.addEventListener("change", () => {
    isPlaying = !prefersReducedMotion.matches;
    if (!isPlaying) seek(STILL);
    update();
  });
  new IntersectionObserver(([entry]) => {
    isVisible = entry.isIntersecting;
    update();
  }).observe(svg);

  seek(isPlaying ? 0 : STILL);
  update();
  return { seek, pause: () => { isPlaying = false; update(); } };
})();
