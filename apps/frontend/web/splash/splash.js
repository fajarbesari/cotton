// Called by flutter_native_splash. Kept out of index.html because the CSP blocks inline scripts.
function removeSplashFromWeb() {
  document.getElementById("splash")?.remove();
  document.getElementById("splash-branding")?.remove();
  document.body.style.background = "transparent";
}
