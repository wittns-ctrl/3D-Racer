"use strict";
// Fills the lists from data.js, and keeps the download buttons up to date.
{
	const RELEASE = "https://api.github.com/repos/wittns-ctrl/3D-Racer/releases/latest";
	const byId = (id) => document.getElementById(id);
	const make = (tag, props = {}, ...children) => {
		const node = Object.assign(document.createElement(tag), props);
		node.append(...children);
		return node;
	};
	const picture = (name, alt, className = "") =>
		make("img", { src: `img/${name}.jpg`, alt, className, loading: "lazy", width: 960, height: 540 });

	// The pictures at the top change by themselves, until somebody pauses them or chooses one.
	{
		const SHOW_FOR = 7000;
		const slides = [byId("slides").firstElementChild], dots = [];
		let now = 0, timer = 0;
		let isPlaying = !matchMedia("(prefers-reduced-motion: reduce)").matches;
		for (const [i, hero] of HERO.entries()) {
			slides[i] ??= make("img", { alt: hero.alt, width: 1920, height: 1080 });
			slides[i].style.setProperty("--middle", hero.middle);
			const dot = make("button", { type: "button", ariaLabel: `Show picture ${i + 1}: ${hero.name}` });
			dot.addEventListener("click", () => { setPlaying(false); show(i); });
			dots.push(dot);
		}
		byId("slides").replaceChildren(...slides);
		byId("dots").append(...dots);
		const load = async (i) => {
			if (slides[i].complete && slides[i].naturalWidth) return;
			if (!slides[i].getAttribute("src")) slides[i].src = `img/${HERO[i].picture}.jpg`;
			await slides[i].decode();
		};
		const show = async (i) => {
			clearTimeout(timer);
			now = i;
			// A picture only appears when it is ready, so the top is never empty. The first one is already there.
			if (!slides[i].classList.contains("on")) await load(i).catch(() => {});
			if (now !== i) return;
			slides.forEach((slide, n) => { slide.classList.toggle("on", n === i); slide.ariaHidden = String(n !== i); });
			dots.forEach((dot, n) => dot.setAttribute("aria-current", String(n === i)));
			byId("caption").textContent = HERO[i].name;
			if (isPlaying) {
				const next = (i + 1) % HERO.length;
				load(next).catch(() => {});
				timer = setTimeout(() => show(next), SHOW_FOR);
			}
		};
		const setPlaying = (value) => {
			isPlaying = value;
			clearTimeout(timer);
			byId("start").classList.toggle("is-still", !value);
			byId("pause").ariaLabel = value ? "Pause the pictures" : "Play the pictures";
		};
		byId("pause").addEventListener("click", () => { setPlaying(!isPlaying); show(isPlaying ? (now + 1) % HERO.length : now); });
		document.addEventListener("visibilitychange", () => { if (document.hidden) clearTimeout(timer); else if (isPlaying) show(now); });
		byId("picker").hidden = false;
		setPlaying(isPlaying);
		show(0);
	}

	// The menu on small screens.
	const setMenu = (isOpen) => {
		byId("top").classList.toggle("is-open", isOpen);
		byId("menu").setAttribute("aria-expanded", String(isOpen));
	};
	byId("menu").addEventListener("click", () => setMenu(byId("menu").getAttribute("aria-expanded") !== "true"));
	byId("links").addEventListener("click", () => setMenu(false));
	document.addEventListener("keydown", (event) => { if (event.key === "Escape") setMenu(false); });

	for (const car of CARS) {
		const item = make("li", {}, picture(car.picture, car.name), make("b", { textContent: car.name }));
		if (car.stars) item.append(make("span", { textContent: `${car.stars} stars` }));
		byId(car.stars ? "cars-locked" : "cars-ready").append(item);
	}

	const drawMap = (points) => {
		const xs = points.map((p) => p[0]), ys = points.map((p) => p[1]);
		const left = Math.min(...xs), top = Math.min(...ys);
		const wide = Math.max(...xs) - left, high = Math.max(...ys) - top;
		const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
		svg.setAttribute("viewBox", `${left} ${top} ${wide} ${high}`);
		svg.setAttribute("aria-hidden", "true");
		const path = document.createElementNS("http://www.w3.org/2000/svg", "path");
		path.setAttribute("d", `M${points.map((p) => p.join(" ")).join("L")}Z`);
		svg.append(path);
		return svg;
	};
	for (const track of TRACKS) {
		const scene = make("div", { className: "scene" },
			picture(`${track.picture}_day`, `${track.name} by day`),
			picture(`${track.picture}_night`, `${track.name} at night`, "dark"));
		const text = make("div", {}, make("h3", { textContent: track.name }), make("p", { textContent: track.about }));
		byId("track-list").append(make("li", {}, scene, make("div", { className: "about" }, text, drawMap(track.points))));
	}
	const setNight = (isNight) => {
		byId("track-list").classList.toggle("is-night", isNight);
		byId("day").setAttribute("aria-pressed", String(!isNight));
		byId("night").setAttribute("aria-pressed", String(isNight));
	};
	byId("day").addEventListener("click", () => setNight(false));
	byId("night").addEventListener("click", () => setNight(true));

	for (const item of CREDITS) {
		byId("credit-list").append(make("li", {},
			make("a", { href: item.link, textContent: item.title }), ` by ${item.author}, ${item.license}`));
	}

	// The big button gives the right version for this device.
	const system = navigator.userAgent;
	const mine = /Android/i.test(system) ? "Android" : /Windows/i.test(system) ? "Windows"
		: /Linux|X11/i.test(system) && !/CrOS/i.test(system) ? "Linux" : "";
	const setMain = () => {
		if (mine) {
			// There are two files for Linux, so its button leads to both.
			byId("main-download").href = mine === "Linux" ? "#linux" : document.querySelector(`#${mine.toLowerCase()} .button`).href;
			byId("main-download").textContent = `Download for ${mine}`;
		}
	};
	setMain();

	// A newer version on GitHub shows up here by itself. Without an answer, the links above stay.
	fetch(RELEASE).then((answer) => (answer.ok ? answer.json() : Promise.reject(answer.status))).then((release) => {
		const files = [...document.querySelectorAll("[data-file]")].map((button) =>
			[button, release.assets.find((asset) => asset.name.endsWith(`_${button.dataset.file}`))]);
		// Never show the number of a version that some of the buttons don't lead to.
		if (files.some(([, asset]) => !asset)) return;
		for (const [button, asset] of files) {
			button.href = asset.browser_download_url;
			document.querySelector(`[data-size="${button.dataset.file}"]`).textContent = `${Math.round(asset.size / 1e6)} MB`;
		}
		document.querySelector("[data-version]").textContent = release.tag_name.replace(/^v/, "");
		setMain();
	}).catch(() => {});
}
