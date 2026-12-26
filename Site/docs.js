(() => {
	const KEY = "fusion-bench-theme";
	const DOCC_KEY = "developer.setting.preferredColorScheme";
	const QUERY_KEY = "fusion-docs-search";
	const EASE = "cubic-bezier(.2, .8, .2, 1)";
	const IS_MAC = /Mac|iPhone|iPad|iPod/i.test(navigator.platform || navigator.userAgent || "");
	const MOD_LABEL = IS_MAC ? "⌘" : "Ctrl";
	const DOCS_BASE = (() => {
		const match = location.pathname.match(/^(\/[^/]+\/docs|\/docs)(?:\/|$)/);
		return match ? match[1] : "/fusion/docs";
	})();
	const SITE_BASE = DOCS_BASE.replace(/\/docs$/, "");
	const media = matchMedia("(prefers-color-scheme: light)");
	const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
	const observedFilters = new WeakSet();

	const KIND_META = {
		article: { label: "Article", tone: "teal" },
		module: { label: "Module", tone: "teal" },
		protocol: { label: "Protocol", tone: "violet" },
		struct: { label: "Struct", tone: "teal" },
		class: { label: "Class", tone: "accent" },
		enum: { label: "Enum", tone: "accent" },
		typealias: { label: "Alias", tone: "violet" },
		associatedtype: { label: "Type", tone: "violet" },
		method: { label: "Method", tone: "pink" },
		func: { label: "Func", tone: "pink" },
		init: { label: "Init", tone: "pink" },
		property: { label: "Property", tone: "teal" },
		case: { label: "Case", tone: "accent" },
		op: { label: "Operator", tone: "pink" },
		subscript: { label: "Subscript", tone: "pink" },
		symbol: { label: "Symbol", tone: "teal" },
		cmd: { label: "⌘", tone: "accent" }
	};

	const SCOPES = [
		{ id: "all", label: "All" },
		{ id: "symbols", label: "Symbols" },
		{ id: "articles", label: "Articles" }
	];

	function read(key) {
		try { return localStorage.getItem(key); } catch { return null; }
	}

	function write(key, value) {
		try { localStorage.setItem(key, value); } catch {}
	}

	function readSession(key) {
		try { return sessionStorage.getItem(key) || ""; } catch { return ""; }
	}

	function writeSession(key, value) {
		try { sessionStorage.setItem(key, value); } catch {}
	}

	function saved() {
		const value = read(KEY);
		return value === "light" || value === "dark" ? value : null;
	}

	function effective() {
		return saved() || (media.matches ? "light" : "dark");
	}

	function headerElement(id) {
		const host = document.querySelector("custom-header");
		return host && host.shadowRoot ? host.shadowRoot.getElementById(id) : null;
	}

	function button() {
		return headerElement("fusion-theme");
	}

	function searchButton() {
		return headerElement("fusion-search");
	}

	function toggleTheme() {
		const toggle = button();
		if (toggle) {
			toggle.classList.remove("press");
			void toggle.offsetWidth;
			toggle.classList.add("press");
			setTimeout(() => toggle.classList.remove("press"), 450);
		}
		const next = effective() === "dark" ? "light" : "dark";
		write(KEY, next);
		write(DOCC_KEY, next);
		apply();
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
		const search = searchButton();
		if (search) {
			const mod = search.querySelector("[data-mod]");
			if (mod && mod.textContent !== MOD_LABEL) mod.textContent = MOD_LABEL;
			search.title = `Search documentation (${MOD_LABEL}K)`;
		}
		return !!toggle;
	}

	write(DOCC_KEY, saved() || "auto");

	document.addEventListener("click", event => {
		const path = event.composedPath();
		const toggle = button();
		if (toggle && path.includes(toggle)) {
			toggleTheme();
			return;
		}
		const search = searchButton();
		if (search && path.includes(search)) {
			palette.open();
		}
	});

	document.addEventListener("pointerenter", event => {
		const search = searchButton();
		if (search && event.composedPath().includes(search)) palette.prefetch();
	}, true);

	media.addEventListener("change", () => {
		if (!saved()) apply();
	});

	window.addEventListener("storage", event => {
		if (event.key === KEY) apply();
	});

	const palette = (() => {
		let backdrop = null;
		let input = null;
		let clearBtn = null;
		let listEl = null;
		let countEl = null;
		let scopeButtons = [];
		let indexPromise = null;
		let docs = null;
		let loadError = false;
		let isOpen = false;
		let scope = "all";
		let results = [];
		let activeIndex = 0;
		let previousFocus = null;
		let previousOverflow = "";

		function quickCommands() {
			const nextMode = effective() === "dark" ? "light" : "dark";
			return [
				{
					id: "cmd-overview",
					title: "Fusion Overview",
					titleLower: "fusion overview",
					subtitle: "Documentation home",
					trailLower: "documentation home",
					section: "Docs",
					type: "cmd",
					badge: "⌘",
					tone: "accent",
					path: "/documentation/fusion",
					href: `${DOCS_BASE}/documentation/fusion/`,
					searchText: "fusion overview documentation home start"
				},
				{
					id: "cmd-benchmarks",
					title: "Benchmarks",
					titleLower: "benchmarks",
					subtitle: "Performance metrics and budgets",
					trailLower: "performance metrics and budgets",
					section: "Site",
					type: "cmd",
					badge: "⌘",
					tone: "accent",
					href: `${SITE_BASE}/benchmarks/`,
					externalRoute: true,
					searchText: "benchmarks performance speed dashboard report"
				},
				{
					id: "cmd-theme",
					title: `Switch to ${nextMode} theme`,
					titleLower: `switch to ${nextMode} theme`,
					subtitle: "Toggle light / dark appearance",
					trailLower: "toggle light dark appearance",
					section: "Action",
					type: "cmd",
					badge: "⌘",
					tone: "accent",
					searchText: "toggle switch light dark theme appearance color mode",
					run: () => {
						toggleTheme();
						render();
					}
				}
			];
		}

		function extractAcronym(title) {
			let out = "";
			for (let i = 0; i < title.length; i++) {
				const ch = title[i];
				const isLetter = (ch >= "A" && ch <= "Z") || (ch >= "a" && ch <= "z");
				if (!isLetter) continue;
				if (i === 0) {
					out += ch.toLowerCase();
					continue;
				}
				const prev = title[i - 1];
				const prevUpper = prev >= "A" && prev <= "Z";
				const prevLower = prev >= "a" && prev <= "z";
				const currUpper = ch >= "A" && ch <= "Z";
				if (!prevUpper && !prevLower) out += ch.toLowerCase();
				else if (prevLower && currUpper) out += ch.toLowerCase();
				else if (prevUpper && currUpper && i + 1 < title.length && title[i + 1] >= "a" && title[i + 1] <= "z") out += ch.toLowerCase();
			}
			return out;
		}

		function flattenIndex(data) {
			const swift = data && data.interfaceLanguages && data.interfaceLanguages.swift;
			if (!Array.isArray(swift) || !swift.length) return [];
			const root = swift[0];
			const items = [];
			const seen = new Set();

			function walk(nodes, trail, section) {
				let currentSection = section;
				for (const node of nodes) {
					if (node.type === "groupMarker") {
						if (!section && node.title) currentSection = node.title;
						continue;
					}
					if (node.path && !seen.has(node.path)) {
						seen.add(node.path);
						const meta = KIND_META[node.type] || KIND_META.symbol;
						const trailText = trail.length ? trail.join(" › ") : "Fusion";
						const title = node.title || "";
						items.push({
							id: node.path,
							title,
							titleLower: title.toLowerCase(),
							acronym: extractAcronym(title),
							subtitle: trailText,
							trailLower: trail.join(" ").toLowerCase(),
							section: currentSection || "",
							type: node.type || "symbol",
							badge: meta.label,
							tone: meta.tone,
							isArticle: node.type === "article",
							depth: trail.length,
							path: node.path,
							href: `${DOCS_BASE}${node.path}`,
							searchText: `${title} ${trailText} ${currentSection || ""} ${node.type || ""}`.toLowerCase()
						});
					}
					if (Array.isArray(node.children) && node.children.length) {
						walk(node.children, node.title ? [...trail, node.title] : trail, currentSection);
					}
				}
			}

			walk(root.children || [], [], "");
			return items;
		}

		function loadIndex() {
			if (docs) return Promise.resolve(docs);
			if (!indexPromise) {
				indexPromise = fetch(`${DOCS_BASE}/index/index.json`)
					.then(response => {
						if (!response.ok) throw new Error(String(response.status));
						return response.json();
					})
					.then(data => {
						docs = flattenIndex(data);
						loadError = false;
						if (isOpen) render();
						return docs;
					})
					.catch(() => {
						loadError = true;
						indexPromise = null;
						if (isOpen) render();
						return [];
					});
			}
			return indexPromise;
		}

		function isBoundary(title, idx) {
			if (idx === 0) return true;
			const prev = title[idx - 1];
			const curr = title[idx];
			if (prev === " " || prev === "." || prev === "(" || prev === "_" || prev === "/" || prev === ":") return true;
			return prev >= "a" && prev <= "z" && curr >= "A" && curr <= "Z";
		}

		function scoreItem(item, fullQuery, tokens) {
			let score = 0;
			const titleLower = item.titleLower || item.title.toLowerCase();
			if (titleLower === fullQuery) score += 240;
			else if (titleLower.startsWith(fullQuery)) score += 130;

			for (const token of tokens) {
				const idx = titleLower.indexOf(token);
				if (idx !== -1) {
					score += isBoundary(item.title, idx) ? 62 : 34;
					if (idx === 0) score += 20;
				} else if (item.trailLower && item.trailLower.includes(token)) {
					score += 28;
				} else if (item.acronym && token.length >= 2 && item.acronym.startsWith(token)) {
					score += 22;
				} else if (item.searchText.includes(token)) {
					score += 12;
				} else {
					return 0;
				}
			}

			if (item.depth === 0) score += 26;
			else if (item.depth === 1) score += 8;
			if (item.isArticle) score += 4;
			score -= Math.min(20, item.title.length * 0.25);
			return score;
		}

		function matchesScope(item) {
			if (scope === "articles") return item.isArticle;
			if (scope === "symbols") return !item.isArticle && item.type !== "cmd";
			return true;
		}

		function computeResults(query) {
			const trimmed = query.trim().toLowerCase();
			const commands = quickCommands();

			if (!trimmed) {
				const groups = [];
				if (scope === "all") {
					groups.push({ label: "Quick actions", items: commands });
				}
				if (docs) {
					if (scope === "all" || scope === "articles") {
						const articles = docs.filter(item => item.isArticle).slice(0, scope === "articles" ? 20 : 6);
						if (articles.length) groups.push({ label: "Articles", items: articles });
					}
					if (scope === "all" || scope === "symbols") {
						const topSymbols = docs.filter(item => !item.isArticle && item.depth === 0).slice(0, scope === "symbols" ? 24 : 10);
						if (topSymbols.length) groups.push({ label: "Core types", items: topSymbols });
					}
				}
				return groups;
			}

			const tokens = trimmed.split(/\s+/).filter(Boolean);
			const scored = [];
			const pool = docs ? [...docs, ...commands] : commands;

			for (const item of pool) {
				if (!matchesScope(item)) continue;
				const s = scoreItem(item, trimmed, tokens);
				if (s > 0) scored.push({ item, score: s });
			}

			scored.sort((a, b) => b.score - a.score || a.item.title.length - b.item.title.length);
			const top = scored.slice(0, 32).map(entry => entry.item);
			return top.length ? [{ label: "Results", items: top, total: scored.length }] : [];
		}

		function appendHighlighted(container, text, tokens) {
			if (!tokens.length) {
				container.textContent = text;
				return;
			}
			const lower = text.toLowerCase();
			const ranges = [];
			for (const token of tokens) {
				if (!token) continue;
				let start = 0;
				while (start < lower.length) {
					const idx = lower.indexOf(token, start);
					if (idx === -1) break;
					ranges.push([idx, idx + token.length]);
					start = idx + token.length;
				}
			}
			if (!ranges.length) {
				container.textContent = text;
				return;
			}
			ranges.sort((a, b) => a[0] - b[0]);
			const merged = [ranges[0]];
			for (let i = 1; i < ranges.length; i++) {
				const last = merged[merged.length - 1];
				if (ranges[i][0] <= last[1]) last[1] = Math.max(last[1], ranges[i][1]);
				else merged.push(ranges[i]);
			}
			let cursor = 0;
			for (const [start, end] of merged) {
				if (start > cursor) container.appendChild(document.createTextNode(text.slice(cursor, start)));
				const mark = document.createElement("mark");
				mark.textContent = text.slice(start, end);
				container.appendChild(mark);
				cursor = end;
			}
			if (cursor < text.length) container.appendChild(document.createTextNode(text.slice(cursor)));
		}

		function activate(item, newTab) {
			if (!item) return;
			if (item.run) {
				item.run();
				return;
			}
			if (newTab && item.href) {
				window.open(item.href, "_blank", "noopener");
				close();
				return;
			}
			close();
			if (item.path && !item.externalRoute) {
				const app = document.getElementById("app");
				const router = app && app.__vue__ && app.__vue__.$router;
				if (router && typeof router.push === "function") {
					Promise.resolve(router.push(item.path)).catch(() => {});
					return;
				}
			}
			if (item.href) location.assign(item.href);
		}

		function updateActive(nextIndex, scroll) {
			if (!results.length) {
				activeIndex = 0;
				return;
			}
			activeIndex = (nextIndex + results.length) % results.length;
			const nodes = listEl.querySelectorAll(".fx-pal-item");
			nodes.forEach((node, idx) => {
				const active = idx === activeIndex;
				node.classList.toggle("is-active", active);
				node.setAttribute("aria-selected", active ? "true" : "false");
				if (active && scroll) node.scrollIntoView({ block: "nearest" });
			});
			const current = nodes[activeIndex];
			if (current && current.id) input.setAttribute("aria-activedescendant", current.id);
			else input.removeAttribute("aria-activedescendant");
		}

		function render() {
			if (!listEl) return;
			const query = input.value;
			clearBtn.hidden = !query;
			const tokens = query.trim().toLowerCase().split(/\s+/).filter(Boolean);
			const groups = computeResults(query);
			results = [];
			listEl.textContent = "";

			scopeButtons.forEach(btn => {
				btn.setAttribute("aria-pressed", btn.dataset.scope === scope ? "true" : "false");
			});

			let totalShown = 0;
			let totalMatched = 0;
			const fragment = document.createDocumentFragment();

			for (const group of groups) {
				const heading = document.createElement("div");
				heading.className = "fx-pal-group";
				heading.textContent = group.label;
				fragment.appendChild(heading);

				if (group.total) totalMatched = group.total;

				for (const item of group.items) {
					const idx = results.length;
					results.push(item);
					totalShown++;

					const row = document.createElement(item.href ? "a" : "button");
					row.className = "fx-pal-item";
					row.id = `fx-pal-opt-${idx}`;
					row.setAttribute("role", "option");
					row.dataset.index = String(idx);
					if (item.href) row.href = item.href;
					else row.type = "button";

					const badge = document.createElement("span");
					badge.className = "fx-pal-kind";
					badge.dataset.tone = item.tone || "teal";
					badge.textContent = item.badge;
					row.appendChild(badge);

					const main = document.createElement("span");
					main.className = "fx-pal-main";

					const title = document.createElement("span");
					title.className = "fx-pal-title";
					appendHighlighted(title, item.title, tokens);
					main.appendChild(title);

					if (item.subtitle) {
						const sub = document.createElement("span");
						sub.className = "fx-pal-sub";
						sub.textContent = item.subtitle;
						main.appendChild(sub);
					}
					row.appendChild(main);

					if (item.section) {
						const chip = document.createElement("span");
						chip.className = "fx-pal-section";
						chip.textContent = item.section;
						row.appendChild(chip);
					}

					row.addEventListener("mousemove", () => {
						if (activeIndex !== idx) updateActive(idx, false);
					});
					row.addEventListener("click", event => {
						if (event.metaKey || event.ctrlKey || event.shiftKey || event.button === 1) {
							close();
							return;
						}
						event.preventDefault();
						activate(item, false);
					});

					fragment.appendChild(row);
				}
			}

			if (!results.length) {
				const empty = document.createElement("div");
				empty.className = "fx-pal-empty";
				if (!docs && !loadError) {
					empty.textContent = "Loading documentation index…";
				} else if (loadError) {
					empty.textContent = "Could not load the documentation index.";
				} else {
					empty.appendChild(document.createTextNode("No matches for "));
					const strong = document.createElement("strong");
					strong.textContent = `“${query.trim()}”`;
					empty.appendChild(strong);
					empty.appendChild(document.createTextNode("."));
				}
				fragment.appendChild(empty);
			}

			listEl.appendChild(fragment);
			if (query.trim()) {
				countEl.textContent = totalMatched > totalShown ? `${totalShown} of ${totalMatched}` : `${totalShown}`;
			} else {
				countEl.textContent = docs ? `${docs.length} entries` : "";
			}

			activeIndex = 0;
			updateActive(0, false);
		}

		function setScope(nextScope) {
			scope = nextScope;
			render();
		}

		function cycleScope(delta) {
			const idx = SCOPES.findIndex(entry => entry.id === scope);
			const next = SCOPES[(idx + delta + SCOPES.length) % SCOPES.length];
			setScope(next.id);
		}

		function build() {
			if (backdrop) return;
			backdrop = document.createElement("div");
			backdrop.className = "fx-pal-backdrop";
			backdrop.hidden = true;
			backdrop.setAttribute("role", "presentation");

			const dialog = document.createElement("div");
			dialog.className = "fx-pal";
			dialog.setAttribute("role", "dialog");
			dialog.setAttribute("aria-modal", "true");
			dialog.setAttribute("aria-label", "Search Fusion documentation");

			const head = document.createElement("div");
			head.className = "fx-pal-head";

			const icon = document.createElementNS("http://www.w3.org/2000/svg", "svg");
			icon.setAttribute("viewBox", "0 0 24 24");
			icon.setAttribute("aria-hidden", "true");
			const circle = document.createElementNS("http://www.w3.org/2000/svg", "circle");
			circle.setAttribute("cx", "11");
			circle.setAttribute("cy", "11");
			circle.setAttribute("r", "7");
			const line = document.createElementNS("http://www.w3.org/2000/svg", "path");
			line.setAttribute("d", "m20 20-3.5-3.5");
			icon.appendChild(circle);
			icon.appendChild(line);
			head.appendChild(icon);

			input = document.createElement("input");
			input.className = "fx-pal-input";
			input.type = "text";
			input.autocomplete = "off";
			input.spellcheck = false;
			input.placeholder = "Search Fusion symbols, articles…";
			input.setAttribute("role", "combobox");
			input.setAttribute("aria-expanded", "true");
			input.setAttribute("aria-controls", "fx-pal-list");
			input.setAttribute("aria-autocomplete", "list");
			head.appendChild(input);

			clearBtn = document.createElement("button");
			clearBtn.className = "fx-pal-clear";
			clearBtn.type = "button";
			clearBtn.hidden = true;
			clearBtn.setAttribute("aria-label", "Clear search");
			clearBtn.textContent = "×";
			clearBtn.addEventListener("click", () => {
				input.value = "";
				writeSession(QUERY_KEY, "");
				render();
				input.focus();
			});
			head.appendChild(clearBtn);

			const escKey = document.createElement("kbd");
			escKey.textContent = "esc";
			head.appendChild(escKey);

			const scopesBar = document.createElement("div");
			scopesBar.className = "fx-pal-scopes";
			scopeButtons = SCOPES.map(entry => {
				const btn = document.createElement("button");
				btn.className = "fx-pal-scope";
				btn.type = "button";
				btn.dataset.scope = entry.id;
				btn.textContent = entry.label;
				btn.setAttribute("aria-pressed", entry.id === scope ? "true" : "false");
				btn.addEventListener("click", () => {
					setScope(entry.id);
					input.focus();
				});
				scopesBar.appendChild(btn);
				return btn;
			});
			countEl = document.createElement("span");
			countEl.className = "fx-pal-count";
			scopesBar.appendChild(countEl);

			listEl = document.createElement("div");
			listEl.className = "fx-pal-list";
			listEl.id = "fx-pal-list";
			listEl.setAttribute("role", "listbox");

			const foot = document.createElement("div");
			foot.className = "fx-pal-foot";
			const hints = [
				[["↑", "↓"], "navigate"],
				[["↵"], "open"],
				[["tab"], "scope"]
			];
			for (const [keys, label] of hints) {
				const hint = document.createElement("span");
				hint.className = "fx-pal-hint";
				for (const key of keys) {
					const kbd = document.createElement("kbd");
					kbd.textContent = key;
					hint.appendChild(kbd);
				}
				hint.appendChild(document.createTextNode(label));
				foot.appendChild(hint);
			}
			const toggleHint = document.createElement("span");
			toggleHint.className = "fx-pal-hint fx-pal-foot-right";
			const modKbd = document.createElement("kbd");
			modKbd.textContent = MOD_LABEL;
			const kKbd = document.createElement("kbd");
			kKbd.textContent = "K";
			toggleHint.appendChild(modKbd);
			toggleHint.appendChild(kKbd);
			toggleHint.appendChild(document.createTextNode("toggle"));
			foot.appendChild(toggleHint);

			dialog.appendChild(head);
			dialog.appendChild(scopesBar);
			dialog.appendChild(listEl);
			dialog.appendChild(foot);
			backdrop.appendChild(dialog);
			document.body.appendChild(backdrop);

			backdrop.addEventListener("pointerdown", event => {
				if (event.target === backdrop) close();
			});

			input.addEventListener("input", () => {
				writeSession(QUERY_KEY, input.value);
				render();
			});

			dialog.addEventListener("keydown", event => {
				if (event.key === "ArrowDown") {
					event.preventDefault();
					updateActive(activeIndex + 1, true);
				} else if (event.key === "ArrowUp") {
					event.preventDefault();
					updateActive(activeIndex - 1, true);
				} else if (event.key === "Enter") {
					event.preventDefault();
					activate(results[activeIndex], event.metaKey || event.ctrlKey);
				} else if (event.key === "Tab") {
					event.preventDefault();
					cycleScope(event.shiftKey ? -1 : 1);
				} else if (event.key === "Escape") {
					event.preventDefault();
					close();
				}
			});
		}

		function open() {
			if (!document.body) return;
			build();
			if (isOpen) {
				input.focus();
				input.select();
				return;
			}
			previousFocus = document.activeElement;
			previousOverflow = document.body.style.overflow;
			document.body.style.overflow = "hidden";
			isOpen = true;
			backdrop.hidden = false;
			input.value = readSession(QUERY_KEY);
			loadIndex();
			render();
			requestAnimationFrame(() => {
				if (!isOpen) return;
				input.focus();
				input.select();
			});
		}

		function close() {
			if (!isOpen || !backdrop) return;
			isOpen = false;
			backdrop.hidden = true;
			document.body.style.overflow = previousOverflow;
			if (previousFocus && typeof previousFocus.focus === "function") {
				try { previousFocus.focus(); } catch {}
			}
			previousFocus = null;
		}

		function toggle() {
			if (isOpen) close();
			else open();
		}

		return {
			open,
			close,
			toggle,
			prefetch: loadIndex
		};
	})();

	window.addEventListener("keydown", event => {
		if ((event.metaKey || event.ctrlKey) && !event.altKey && !event.shiftKey && event.key.toLowerCase() === "k") {
			event.preventDefault();
			event.stopPropagation();
			palette.toggle();
		}
	}, true);

	function attachFilter(wrap) {
		if (!wrap || observedFilters.has(wrap)) return;
		observedFilters.add(wrap);

		let activeAnim = null;
		let contentAnim = null;
		let ghost = null;
		let openHeight = 0;

		function clearGhost() {
			if (ghost && ghost.parentNode) ghost.remove();
			ghost = null;
		}

		function stopAnims() {
			if (activeAnim) {
				activeAnim.cancel();
				activeAnim = null;
			}
			if (contentAnim) {
				contentAnim.cancel();
				contentAnim = null;
			}
		}

		function closedHeight() {
			const top = wrap.querySelector(".filter__top-wrapper");
			const style = getComputedStyle(wrap);
			const borders = (parseFloat(style.borderTopWidth) || 0) + (parseFloat(style.borderBottomWidth) || 0);
			return (top ? top.offsetHeight : 38) + borders;
		}

		const observer = new MutationObserver(mutations => {
			let addedTags = null;
			let removedTags = null;
			for (const mutation of mutations) {
				for (const node of mutation.addedNodes) {
					if (node.nodeType === 1 && node.classList.contains("filter__suggested-tags")) addedTags = node;
				}
				for (const node of mutation.removedNodes) {
					if (node.nodeType === 1 && node.classList.contains("filter__suggested-tags")) removedTags = node;
				}
			}
			if (!addedTags && !removedTags) return;
			if (reducedMotion.matches || typeof wrap.animate !== "function") {
				stopAnims();
				clearGhost();
				return;
			}

			if (addedTags) {
				const fromHeight = activeAnim ? wrap.getBoundingClientRect().height : closedHeight();
				const fromRadius = activeAnim ? getComputedStyle(wrap).borderRadius : "20px";
				stopAnims();
				clearGhost();
				const toHeight = wrap.offsetHeight;
				openHeight = toHeight;
				if (toHeight <= fromHeight + 1) return;
				const anim = wrap.animate(
					[
						{ height: `${fromHeight}px`, borderRadius: fromRadius },
						{ height: `${toHeight}px`, borderRadius: "18px" }
					],
					{ duration: 280, easing: EASE }
				);
				activeAnim = anim;
				contentAnim = addedTags.animate(
					[
						{ opacity: 0, transform: "translateY(10px)" },
						{ opacity: 1, transform: "translateY(0)" }
					],
					{ duration: 250, easing: EASE }
				);
				anim.onfinish = () => {
					if (activeAnim === anim) activeAnim = null;
				};
				anim.oncancel = () => {
					if (activeAnim === anim) activeAnim = null;
				};
			} else if (removedTags && !wrap.querySelector(".filter__suggested-tags")) {
				const fromHeight = activeAnim ? wrap.getBoundingClientRect().height : openHeight;
				const fromRadius = activeAnim ? getComputedStyle(wrap).borderRadius : "18px";
				stopAnims();
				clearGhost();
				const toHeight = closedHeight();
				if (!fromHeight || fromHeight <= toHeight + 1) return;
				ghost = removedTags.cloneNode(true);
				ghost.classList.remove("filter__suggested-tags");
				ghost.classList.add("fx-filter-ghost");
				ghost.removeAttribute("id");
				ghost.setAttribute("aria-hidden", "true");
				wrap.appendChild(ghost);
				const anim = wrap.animate(
					[
						{ height: `${fromHeight}px`, borderRadius: fromRadius },
						{ height: `${toHeight}px`, borderRadius: "20px" }
					],
					{ duration: 210, easing: EASE }
				);
				activeAnim = anim;
				contentAnim = ghost.animate(
					[
						{ opacity: 1, transform: "translateY(0)" },
						{ opacity: 0, transform: "translateY(8px)" }
					],
					{ duration: 180, easing: EASE, fill: "forwards" }
				);
				anim.onfinish = () => {
					if (activeAnim === anim) {
						activeAnim = null;
						clearGhost();
					}
				};
				anim.oncancel = () => {
					if (activeAnim === anim) activeAnim = null;
				};
			}
		});

		observer.observe(wrap, { childList: true });
	}

	function attachFilters() {
		document.querySelectorAll(".navigator-filter .filter__wrapper").forEach(attachFilter);
	}

	function attachFromEvent(event) {
		const target = event.target;
		if (target && target.closest) attachFilter(target.closest(".navigator-filter .filter__wrapper"));
	}

	document.addEventListener("pointerdown", attachFromEvent, true);
	document.addEventListener("focusin", attachFromEvent, true);

	function watch() {
		attachFilters();
		if (apply()) return;
		const observer = new MutationObserver(() => {
			attachFilters();
			if (apply()) observer.disconnect();
		});
		observer.observe(document.body, { childList: true, subtree: true });
	}

	if (document.body) watch();
	else document.addEventListener("DOMContentLoaded", watch, { once: true });
})();
