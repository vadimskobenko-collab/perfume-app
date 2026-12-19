(() => {
  "use strict";
  const script = document.currentScript;
  const base = script ? new URL(".", script.src) : new URL("./assets/", document.baseURI);
  const discount = document.getElementById("volumePromoImage");
  const delivery = document.getElementById("volumeDeliveryImage");

  function revealWhenLoaded(image) {
    if (!image) return;
    image.addEventListener("load", () => image.classList.add("is-loaded"), { once: true });
    image.addEventListener("error", () => console.error("Banner image failed:", image.currentSrc || image.src), { once: true });
    if (image.complete && image.naturalWidth > 0) image.classList.add("is-loaded");
  }

  revealWhenLoaded(discount);

  async function loadDelivery() {
    if (!delivery) return;
    try {
      const responses = await Promise.all(
        [1, 2, 3, 4].map(async (n) => {
          const url = new URL("gagarin-free-delivery.webp.part" + n + "?v=1", base);
          const response = await fetch(url, { cache: "no-cache" });
          if (!response.ok) throw new Error("Не загружена часть баннера " + n + ": HTTP " + response.status);
          return response.arrayBuffer();
        })
      );
      const total = responses.reduce((sum, part) => sum + part.byteLength, 0);
      const bytes = new Uint8Array(total);
      let offset = 0;
      for (const part of responses) {
        bytes.set(new Uint8Array(part), offset);
        offset += part.byteLength;
      }
      const isWebP = bytes.length >= 12 &&
        bytes[0] === 0x52 && bytes[1] === 0x49 &&
        bytes[2] === 0x46 && bytes[3] === 0x46 &&
        bytes[8] === 0x57 && bytes[9] === 0x45 &&
        bytes[10] === 0x42 && bytes[11] === 0x50;
      if (!isWebP) throw new Error("Собранный баннер не является WebP");
      const expectedLength = new DataView(bytes.buffer).getUint32(4, true) + 8;
      if (expectedLength !== bytes.length) throw new Error("Размер собранного WebP не совпадает с заголовком");
      const objectUrl = URL.createObjectURL(new Blob([bytes], { type: "image/webp" }));
      revealWhenLoaded(delivery);
      delivery.src = objectUrl;
    } catch (error) {
      console.error("Не удалось загрузить баннер бесплатной доставки:", error);
    }
  }
  loadDelivery();

  const track = document.getElementById("volumeCarouselTrack");
  const dots = Array.from(document.querySelectorAll(".volume-carousel-dot"));
  const carousel = document.getElementById("volumeCarousel");
  if (!track || !carousel || dots.length !== 4 || track.children.length !== 4) return;

  let active = 0;
  let timer = null;
  let touchStartX = 0;
  const show = (index) => {
    active = (index + dots.length) % dots.length;
    track.style.transform = "translate3d(-" + (active * 100) + "%,0,0)";
    dots.forEach((dot, i) => {
      dot.classList.toggle("active", i === active);
      if (i === active) dot.setAttribute("aria-current", "true");
      else dot.removeAttribute("aria-current");
    });
  };
  const restart = () => {
    if (timer) clearInterval(timer);
    timer = setInterval(() => show(active + 1), 5000);
  };
  dots.forEach((dot, i) => dot.addEventListener("click", () => { show(i); restart(); }));
  carousel.addEventListener("touchstart", (event) => {
    touchStartX = event.changedTouches[0].clientX;
  }, { passive: true });
  carousel.addEventListener("touchend", (event) => {
    const delta = event.changedTouches[0].clientX - touchStartX;
    if (Math.abs(delta) > 40) { show(active + (delta < 0 ? 1 : -1)); restart(); }
  }, { passive: true });
  show(0);
  restart();
})();