"use strict";
// Bends the picture behind the edges of every .glass, like thick glass does. Only browsers built on
// Chromium (Chrome, Edge, Brave) can do that. The others show the frosted glass of style.css.
if (/Chrome\//.test(navigator.userAgent) && CSS.supports("backdrop-filter", "blur(1px)")) {
	const EDGE = 36; // How wide the bent edge is, in pixels.
	const BEND = 70; // How far the edge shifts the picture, in pixels.
	const SVG = "http://www.w3.org/2000/svg";
	const holder = document.createElementNS(SVG, "svg");
	holder.setAttribute("width", "0");
	holder.setAttribute("height", "0");
	holder.setAttribute("aria-hidden", "true");
	holder.style.position = "absolute";
	document.body.append(holder);

	// Red says how far to shift sideways, green how far up or down. 128 means not at all.
	const drawMap = (width, height, radius) => {
		const canvas = Object.assign(document.createElement("canvas"), { width, height });
		const context = canvas.getContext("2d");
		const image = context.createImageData(width, height);
		for (let y = 0; y < height; y++) {
			for (let x = 0; x < width; x++) {
				const fromX = x + 0.5 - width / 2, fromY = y + 0.5 - height / 2;
				const cornerX = Math.abs(fromX) - width / 2 + radius, cornerY = Math.abs(fromY) - height / 2 + radius;
				let outX = 0, outY = 0, inside;
				if (cornerX > 0 && cornerY > 0) {
					const far = Math.hypot(cornerX, cornerY);
					outX = cornerX / far;
					outY = cornerY / far;
					inside = radius - far;
				} else if (cornerX > cornerY) {
					outX = 1;
					inside = radius - cornerX;
				} else {
					outY = 1;
					inside = radius - cornerY;
				}
				const bend = Math.max(0, 1 - Math.max(inside, 0) / EDGE) ** 2;
				const at = (y * width + x) * 4;
				image.data[at] = 128 - 127 * bend * outX * Math.sign(fromX);
				image.data[at + 1] = 128 - 127 * bend * outY * Math.sign(fromY);
				image.data[at + 2] = 128;
				image.data[at + 3] = 255;
			}
		}
		context.putImageData(image, 0, 0);
		return canvas.toDataURL();
	};

	const bend = (glass, id) => {
		const width = Math.round(glass.offsetWidth), height = Math.round(glass.offsetHeight);
		if (!width || !height) return;
		const radius = Math.min(parseFloat(getComputedStyle(glass).borderTopLeftRadius) || 0, width / 2, height / 2);
		const filter = document.createElementNS(SVG, "filter");
		const set = (node, values) => { for (const [name, value] of Object.entries(values)) node.setAttribute(name, value); return node; };
		// A new name each time, or the browser keeps using the old size.
		const name = `glass-${id}-${width}-${height}`;
		if (document.getElementById(name)) return;
		set(filter, { id: name, filterUnits: "userSpaceOnUse", x: 0, y: 0, width, height, "color-interpolation-filters": "sRGB" });
		filter.append(
			set(document.createElementNS(SVG, "feImage"), { href: drawMap(width, height, radius), x: 0, y: 0, width, height, result: "map", preserveAspectRatio: "none" }),
			set(document.createElementNS(SVG, "feDisplacementMap"), { in: "SourceGraphic", in2: "map", scale: BEND * 2, xChannelSelector: "R", yChannelSelector: "G" }));
		holder.querySelector(`[id^="glass-${id}-"]`)?.remove();
		holder.append(filter);
		glass.style.setProperty("--bend", `url(#${name})`);
	};

	const seen = new ResizeObserver((changes) => { for (const { target } of changes) bend(target, target.dataset.glass); });
	document.querySelectorAll(".glass").forEach((glass, i) => { glass.dataset.glass = i; seen.observe(glass); });
}
