// Tells Hum which video is playing on this page (title, site, position) and carries out
// Hum's play, pause and seek. Nothing else about the page leaves Safari.
(() => {
  if (window.__humVideo) return;
  window.__humVideo = true;

  const pick = () => {
    const videos = [...document.querySelectorAll("video")].filter(v => v.duration > 0 && v.readyState > 0);
    if (!videos.length) return null;
    const playing = videos.filter(v => !v.paused);
    const pool = playing.length ? playing : videos;
    return pool.sort((a, b) => b.clientWidth * b.clientHeight - a.clientWidth * a.clientHeight)[0];
  };

  const artwork = () => {
    const art = navigator.mediaSession?.metadata?.artwork || [];
    const best = [...art].sort((a, b) => (parseInt(b.sizes) || 0) - (parseInt(a.sizes) || 0))[0];
    if (best?.src) return new URL(best.src, location.href).href;
    const og = document.querySelector('meta[property="og:image"]')?.content;
    return og ? new URL(og, location.href).href : "";
  };

  let lastSent = 0;
  let wasPlaying = false;
  const report = (force) => {
    const video = pick();
    if (!video) {
      if (wasPlaying) { wasPlaying = false; send({ gone: true }); }
      return;
    }
    const now = Date.now();
    if (!force && now - lastSent < 1000) return;
    lastSent = now;
    wasPlaying = !video.paused;
    const meta = navigator.mediaSession?.metadata;
    send({
      title: meta?.title || document.title.replace(/ - YouTube$/, ""),
      artist: meta?.artist || location.hostname.replace(/^www\./, ""),
      album: meta?.album || "",
      artwork: artwork(),
      position: video.currentTime,
      duration: isFinite(video.duration) ? video.duration : 0,
      paused: video.paused,
      site: location.hostname
    });
  };

  const send = (state) => {
    try {
      browser.runtime.sendMessage({ type: "state", state }).then(reply => {
        if (reply && reply.command) apply(reply.command);
      }).catch(() => {});
    } catch (e) {}
  };

  const apply = (command) => {
    const video = pick();
    if (!video) return;
    if (command.action === "playPause") video.paused ? video.play() : video.pause();
    if (command.action === "seek" && typeof command.position === "number") video.currentTime = command.position;
    if (command.action === "skip") video.currentTime = Math.min(video.duration, video.currentTime + 10);
    if (command.action === "back") video.currentTime = Math.max(0, video.currentTime - 10);
    setTimeout(() => report(true), 150);
  };

  ["play", "pause", "seeked", "ended", "loadedmetadata"].forEach(name =>
    document.addEventListener(name, () => report(true), true));
  setInterval(() => report(false), 1000);
})();
