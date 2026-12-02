(() => {
	if (document.querySelector("[data-site-nav]")) return;

	const path = location.pathname;
	const items = [
		{
			label: "Home",
			href: "/fusion/",
			active: () => path === "/fusion/" || path === "/fusion/index.html",
			icon: "M3.5 11 12 4l8.5 7M6 9.5V20h12V9.5"
		},
		{
			label: "Docs",
			href: "/fusion/docs/documentation/fusion/",
			active: () => path.startsWith("/fusion/docs/"),
			icon: "M5 4.5h10.5a2.5 2.5 0 0 1 2.5 2.5v12.5H7.5A2.5 2.5 0 0 1 5 17zM9 8.5h6"
		},
		{
			label: "Benchmarks",
			href: "/fusion/benchmarks/",
			active: () => path.startsWith("/fusion/benchmarks/"),
			icon: "M4 19V11M10 19V5M16 19v-6M22 19H2"
		},
		{
			label: "GitHub",
			href: "https://github.com/db-in/fusion",
			external: true,
			icon: "M7 17 17 7M9 7h8v8"
		}
	];

	const nav = document.createElement("nav");
	nav.className = "site-nav";
	nav.dataset.siteNav = "";
	nav.setAttribute("aria-label", "Fusion sites");

	items.forEach(item => {
		const link = document.createElement("a");
		link.href = item.href;
		if (item.external) {
			link.target = "_blank";
			link.rel = "noopener";
		}
		if (item.active && item.active()) link.setAttribute("aria-current", "page");
		const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
		svg.setAttribute("viewBox", "0 0 24 24");
		svg.setAttribute("aria-hidden", "true");
		const d = document.createElementNS("http://www.w3.org/2000/svg", "path");
		d.setAttribute("d", item.icon);
		svg.appendChild(d);
		link.appendChild(svg);
		link.appendChild(document.createTextNode(item.label));
		nav.appendChild(link);
	});

	document.body.appendChild(nav);
})();
