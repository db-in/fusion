(() => {
	const KEY = "fusion-bench-theme";
	const DOCC_KEY = "developer.setting.preferredColorScheme";
	const media = matchMedia("(prefers-color-scheme: light)");

	function read(key) {
		try { return localStorage.getItem(key); } catch { return null; }
	}

	function write(key, value) {
		try { localStorage.setItem(key, value); } catch {}
	}

	function saved() {
		const value = read(KEY);
		return value === "light" || value === "dark" ? value : null;
	}

	function effective() {
		return saved() || (media.matches ? "light" : "dark");
	}

	function button() {
		const host = document.querySelector("custom-header");
		return host && host.shadowRoot ? host.shadowRoot.getElementById("fusion-theme") : null;
	}

	function apply() {
		const scheme = saved() || "auto";
		const mode = effective();
		if (document.body && document.body.dataset.colorScheme !== scheme) document.body.dataset.colorScheme = scheme;
		const host = document.querySelector("custom-header");
		if (host) host.dataset.theme = mode;
		const toggle = button();
		if (toggle) {
			toggle.dataset.mode = mode;
			toggle.setAttribute("aria-label", mode === "dark" ? "Switch to light theme" : "Switch to dark theme");
			toggle.title = saved() ? `${mode} theme (saved)` : `${mode} theme (following the system)`;
		}
		return !!toggle;
	}

	write(DOCC_KEY, saved() || "auto");

	document.addEventListener("click", event => {
		const toggle = button();
		if (!toggle || !event.composedPath().includes(toggle)) return;
		toggle.classList.remove("press");
		void toggle.offsetWidth;
		toggle.classList.add("press");
		setTimeout(() => toggle.classList.remove("press"), 450);
		const next = effective() === "dark" ? "light" : "dark";
		write(KEY, next);
		write(DOCC_KEY, next);
		apply();
	});

	media.addEventListener("change", () => {
		if (!saved()) apply();
	});

	window.addEventListener("storage", event => {
		if (event.key === KEY) apply();
	});

	function watch() {
		if (apply()) return;
		const observer = new MutationObserver(() => {
			if (apply()) observer.disconnect();
		});
		observer.observe(document.body, { childList: true, subtree: true });
	}

	if (document.body) watch();
	else document.addEventListener("DOMContentLoaded", watch, { once: true });
})();
