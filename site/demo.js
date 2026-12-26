// The panel, and the display it's connected to.

{
  const $ = (id) => document.getElementById(id);

  // The app's own choices: ActivityController.availableIntervalMinutes and
  // DisplayDimmingController.availableDelayMinutes and previewDelay.
  const INTERVALS = [1, 2, 3, 4, 5, 10, 15];
  const DELAYS = [1, 2, 5, 10, 15, 30, 60];
  const PREVIEW_DELAY = 1500;

  /** How long the display shows a change of the brightness or of the notifications. */
  const LOOK = 3500;
  /** In the app any input counts. Here a hand resting on the mouse doesn't: it takes this many pixels. */
  const STILL_ENOUGH = 30;

  const display = createDisplay($("monitor").appendChild(
    document.createElementNS("http://www.w3.org/2000/svg", "g")
  ), "monitor");

  /** "bright", "waiting" for a preview, "preview" until there is input, or "look" for a while. */
  let mode = "bright";
  let timer = null;
  let pointer = null;

  const isDimmed = () => mode === "preview" || mode === "look";
  const percent = () => `${$("brightness").value}%`;
  const notifications = () => ($("with").checked ? 3 : 0);

  function say(text) {
    if ($("monitor-status").textContent !== text) $("monitor-status").textContent = text;
  }

  function enter(next, { after = null, then = null } = {}) {
    clearTimeout(timer);
    mode = next;
    pointer = null;
    if (after !== null) timer = setTimeout(then, after);
    wake();
  }

  function brighten(text) {
    enter("bright");
    say(text);
  }

  /** Dims at once, to show what a control does. */
  function look(text) {
    enter("look", { after: LOOK, then: () => brighten("Press Preview Dimming to see it as you would when away.") });
    say(text);
  }

  function preview() {
    enter("waiting", { after: PREVIEW_DELAY, then: () => {
      enter("preview");
      say(`Dimmed to ${percent()}. Move the mouse, tap or press a key to get the brightness back.`);
    } });
    say("Now leave the mouse alone for a moment…");
  }

  function userDidInteract() {
    if (mode === "waiting") preview();
    else if (mode === "preview") brighten("Everything is back as it was.");
  }

  // MARK: Input, which matters only during a preview

  addEventListener("pointermove", (event) => {
    if (mode !== "waiting" && mode !== "preview") return;
    pointer ??= { x: event.clientX, y: event.clientY };
    if (Math.hypot(event.clientX - pointer.x, event.clientY - pointer.y) > STILL_ENOUGH) userDidInteract();
  });
  for (const type of ["pointerdown", "keydown", "wheel"]) {
    addEventListener(type, userDidInteract, { passive: true, capture: true });
  }

  // MARK: The panel

  const fill = (slider) =>
    slider.style.setProperty("--part", (slider.value - slider.min) / (slider.max - slider.min));

  function connectMinutes(id, choices) {
    const update = () => {
      const minutes = choices[$(id).value];
      $(`${id}-value`).textContent = `${minutes} min`;
      $(id).setAttribute("aria-valuetext", minutes === 1 ? "1 minute" : `${minutes} minutes`);
      fill($(id));
    };
    $(id).addEventListener("input", update);
    update();
  }
  connectMinutes("interval", INTERVALS);
  connectMinutes("delay", DELAYS);

  function updateBrightness() {
    $("brightness-value").textContent = percent();
    $("brightness").setAttribute("aria-valuetext", percent());
    fill($("brightness"));
  }
  $("brightness").addEventListener("input", () => {
    updateBrightness();
    look(`This is ${percent()}.`);
  });
  updateBrightness();

  function setOn(isOn) {
    $("enabled").checked = isOn;
    $("owl").setAttribute("aria-pressed", isOn);
    $("owl").querySelector("use").setAttribute("href", isOn ? "#owl-on" : "#owl-off");
    $("status").querySelector("use").setAttribute("href", isOn ? "#symbol-check" : "#owl-off");
    $("status").querySelector("span").textContent = isOn ? "Active — Mac Will Stay Awake" : "Inactive";
    wake();
  }
  $("enabled").addEventListener("change", () => setOn($("enabled").checked));
  $("owl").addEventListener("click", () => setOn(!$("enabled").checked));

  $("preview").addEventListener("click", preview);
  $("panel").addEventListener("submit", (event) => event.preventDefault());

  for (const id of ["without", "with"]) {
    $(id).addEventListener("change", () => look(notifications() > 0
      ? "Dimmed, with three notifications waiting."
      : "Dimmed, with nothing waiting: there’s no badge."));
  }

  $("about").addEventListener("click", () => $("about-dialog").showModal());

  function setRunning(isRunning) {
    $("panel").hidden = !isRunning;
    $("owl").hidden = !isRunning;
    $("quit-note").hidden = isRunning;
    // It always starts off.
    setOn(false);
  }
  $("quit").addEventListener("click", () => {
    setRunning(false);
    brighten("");
    $("reopen").focus();
  });
  $("reopen").addEventListener("click", () => {
    setRunning(true);
    $("owl").focus();
    say("Idleowl always starts off. Click the owl to turn it on.");
  });

  // MARK: The display

  let brightness = 1, badge = 0, seconds = 0, place = 0, placed = 0, last = null, frame = null, isVisible = false;

  function wake() {
    if (frame === null && isVisible) frame = requestAnimationFrame(tick);
  }

  function draw() {
    display.render({
      seconds, brightness, badge, place,
      finished: notifications(),
      time: "6:41 PM",
      owl: $("panel").hidden ? null : $("enabled").checked ? "on" : "off",
    });
  }
  draw();

  function tick(now) {
    const isStill = prefersReducedMotion.matches;
    const elapsed = last === null ? 0 : Math.min(0.1, (now - last) / 1000);
    last = now;
    if (!isStill) seconds += elapsed;

    const approach = (from, to, rate) => {
      const next = isStill ? to : lerp(from, to, 1 - Math.exp(-elapsed * rate));
      return Math.abs(next - to) < 0.004 ? to : next;
    };
    const dimTo = $("brightness").value / 100;
    brightness = approach(brightness, isDimmed() ? dimTo : 1, 9);

    // As in the app, the badge moves every five seconds or so.
    const isDue = seconds - placed > 5;
    badge = approach(badge, isDimmed() && notifications() > 0 && !isDue ? 1 : 0, 12);
    if (badge === 0 && isDue) {
      place += 1;
      placed = seconds;
    }

    draw();
    frame = isVisible && !isStill ? requestAnimationFrame(tick) : null;
  }

  new IntersectionObserver(([entry]) => {
    isVisible = entry.isIntersecting;
    last = null;
    wake();
  }).observe($("monitor"));

  // MARK: Install

  $("copy").addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText($("commands").textContent);
      $("copy").textContent = "Copied";
    } catch {
      // Without access to the clipboard, select them instead.
      getSelection().selectAllChildren($("commands"));
      $("copy").textContent = "Selected";
    }
    setTimeout(() => { $("copy").textContent = "Copy"; }, 2000);
  });
}
