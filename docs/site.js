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

	for (const car of CARS) {
		const need = car.stars ? `${car.stars} stars to unlock` : "Ready to drive";
		byId("car-list").append(make("li", {},
			picture(car.picture, car.name),
			make("b", { textContent: car.name }),
			make("span", { textContent: need, className: car.stars ? "" : "ready" })));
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
			byId("main-download").href = document.querySelector(`#${mine.toLowerCase()} .button`).href;
			byId("main-download").textContent = `Download for ${mine}`;
		}
	};
	setMain();

	// A newer version on GitHub shows up here by itself. Without an answer, the links above stay.
	fetch(RELEASE).then((answer) => (answer.ok ? answer.json() : Promise.reject(answer.status))).then((release) => {
		const files = [...document.querySelectorAll("[data-file]")].map((button) =>
			[button, release.assets.find((asset) => asset.name.endsWith(`_${button.dataset.file}`))]);
		if (files.some(([, asset]) => !asset)) return;
		for (const [button, asset] of files) {
			button.href = asset.browser_download_url;
			document.querySelector(`[data-size="${button.dataset.file}"]`).textContent = `${Math.round(asset.size / 1e6)} MB`;
		}
		document.querySelector("[data-version]").textContent = release.tag_name.replace(/^v/, "");
		setMain();
	}).catch(() => {});
}
