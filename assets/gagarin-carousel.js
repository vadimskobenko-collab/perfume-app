(() => {
  "use strict";
  const discount = document.getElementById("volumePromoImage");
  const delivery = document.getElementById("volumeDeliveryImage");

  function revealWhenLoaded(image) {
    if (!image) return;
    image.addEventListener("load", () => image.classList.add("is-loaded"), { once: true });
    image.addEventListener("error", () => console.error("Banner image failed:", image.currentSrc || image.src), { once: true });
    if (image.complete && image.naturalWidth > 0) image.classList.add("is-loaded");
  }

  revealWhenLoaded(discount);

  revealWhenLoaded(delivery);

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