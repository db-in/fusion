(() => {
	const KEY = "fusion-bench-theme";
	const root = document.documentElement;
	const media = matchMedia("(prefers-color-scheme: light)");
	const reduce = matchMedia("(prefers-reduced-motion: reduce)");
	const button = document.getElementById("theme");

	function stored() {
		try { return localStorage.getItem(KEY); } catch { return null; }
	}

	function current() {
		return root.dataset.theme || (media.matches ? "light" : "dark");
	}

	function applyTheme(mode, save) {
		if (mode === "light" || mode === "dark") root.dataset.theme = mode;
		else delete root.dataset.theme;
		if (save) {
			try { localStorage.setItem(KEY, mode); } catch {}
		}
		const now = current();
		button.dataset.mode = now;
		button.setAttribute("aria-label", now === "dark" ? "Switch to light theme" : "Switch to dark theme");
		button.title = stored() ? `${now} theme (saved)` : `${now} theme (following the system)`;
		orbit.palette();
	}

	button.addEventListener("click", () => {
		button.classList.remove("press");
		void button.offsetWidth;
		button.classList.add("press");
		setTimeout(() => button.classList.remove("press"), 450);
		applyTheme(current() === "dark" ? "light" : "dark", true);
	});

	media.addEventListener("change", () => {
		if (!stored()) applyTheme(null, false);
	});

	const copy = document.getElementById("copy");
	copy.addEventListener("click", async () => {
		const text = document.getElementById("snippet").textContent.trim();
		try {
			await navigator.clipboard.writeText(text);
		} catch {
			const area = document.createElement("textarea");
			area.value = text;
			document.body.appendChild(area);
			area.select();
			document.execCommand("copy");
			area.remove();
		}
		copy.textContent = "Copied";
		copy.classList.add("done");
		setTimeout(() => {
			copy.textContent = "Copy";
			copy.classList.remove("done");
		}, 1600);
	});

	const reveals = document.querySelectorAll(".reveal");
	if ("IntersectionObserver" in window && !reduce.matches) {
		const io = new IntersectionObserver(entries => {
			entries.forEach(entry => {
				if (entry.isIntersecting) {
					entry.target.classList.add("in");
					io.unobserve(entry.target);
				}
			});
		}, { rootMargin: "0px 0px -8% 0px", threshold: 0.08 });
		reveals.forEach(el => io.observe(el));
	} else {
		reveals.forEach(el => el.classList.add("in"));
	}

	const orbit = (() => {
		const canvas = document.getElementById("orbit");
		const ctx = canvas.getContext("2d");
		const rings = [
			{ rx: 0.19, ry: 0.07, tilt: -0.32, speed: 0.22, count: 1 },
			{ rx: 0.29, ry: 0.105, tilt: 0.26, speed: -0.15, count: 2 },
			{ rx: 0.40, ry: 0.15, tilt: -0.14, speed: 0.1, count: 3 },
			{ rx: 0.53, ry: 0.2, tilt: 0.42, speed: -0.07, count: 4 }
		];
		const colors = { teal: "#43d6c0", accent: "#f4d28e", pink: "#f49ac1", line: "rgba(160,220,215,.2)" };
		let w = 0, h = 0, dpr = 1, raf = 0, last = 0, t = 0;

		function read() {
			const css = getComputedStyle(root);
			colors.teal = css.getPropertyValue("--teal").trim() || colors.teal;
			colors.accent = css.getPropertyValue("--accent").trim() || colors.accent;
			colors.pink = css.getPropertyValue("--pink").trim() || colors.pink;
			colors.line = css.getPropertyValue("--line-2").trim() || colors.line;
		}

		function resize() {
			dpr = Math.min(window.devicePixelRatio || 1, 2);
			w = window.innerWidth;
			h = Math.max(window.innerHeight, 720);
			canvas.width = Math.round(w * dpr);
			canvas.height = Math.round(h * dpr);
			canvas.style.height = `${h}px`;
			ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
			read();
			draw(t);
		}

		function point(ring, angle, cx, cy, scale) {
			const x = Math.cos(angle) * ring.rx * scale;
			const y = Math.sin(angle) * ring.ry * scale;
			const c = Math.cos(ring.tilt), s = Math.sin(ring.tilt);
			return [cx + x * c - y * s, cy + x * s + y * c];
		}

		function draw(time) {
			ctx.clearRect(0, 0, w, h);
			const scale = Math.max(w, 900);
			const cx = w * 0.5;
			const cy = Math.min(h * 0.42, 420);
			ctx.lineWidth = 1;
			ctx.strokeStyle = colors.line;
			rings.forEach((ring, i) => {
				ctx.beginPath();
				for (let a = 0; a <= 64; a++) {
					const [x, y] = point(ring, (a / 64) * Math.PI * 2, cx, cy, scale);
					if (a === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
				}
				ctx.globalAlpha = 0.85 - i * 0.14;
				ctx.stroke();
			});
			ctx.globalAlpha = 1;
			const dots = [colors.teal, colors.accent, colors.pink, colors.teal, colors.accent];
			let k = 0;
			rings.forEach(ring => {
				for (let n = 0; n < ring.count; n++) {
					const angle = time * ring.speed + (n / ring.count) * Math.PI * 2;
					const [x, y] = point(ring, angle, cx, cy, scale);
					ctx.beginPath();
					ctx.fillStyle = dots[k % dots.length];
					ctx.shadowColor = dots[k % dots.length];
					ctx.shadowBlur = 14;
					ctx.arc(x, y, 3.2, 0, Math.PI * 2);
					ctx.fill();
					k++;
				}
			});
			ctx.shadowBlur = 0;
			const core = ctx.createRadialGradient(cx, cy, 0, cx, cy, 90);
			core.addColorStop(0, colors.accent);
			core.addColorStop(0.45, colors.teal);
			core.addColorStop(1, "rgba(67,214,192,0)");
			ctx.globalAlpha = 0.5;
			ctx.fillStyle = core;
			ctx.beginPath();
			ctx.arc(cx, cy, 90, 0, Math.PI * 2);
			ctx.fill();
			ctx.globalAlpha = 1;
		}

		function frame(now) {
			if (!last) last = now;
			t += (now - last) / 1000;
			last = now;
			draw(t);
			raf = requestAnimationFrame(frame);
		}

		function start() {
			if (raf || reduce.matches || document.hidden) return;
			last = 0;
			raf = requestAnimationFrame(frame);
		}

		function stop() {
			cancelAnimationFrame(raf);
			raf = 0;
		}

		window.addEventListener("resize", () => { resize(); });
		document.addEventListener("visibilitychange", () => (document.hidden ? stop() : start()));
		reduce.addEventListener("change", () => (reduce.matches ? stop() : start()));

		resize();
		start();

		return { palette: () => { read(); if (!raf) draw(t); } };
	})();

	applyTheme(stored(), false);
})();
