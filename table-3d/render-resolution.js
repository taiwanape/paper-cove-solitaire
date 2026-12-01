(() => {
	const canvas = document.getElementById('canvas');
	const hdLongSide = 1920;
	const hdShortSide = 1080;
	const maxSide = 3840;
	const maxPixels = 3840 * 2160;

	Object.assign(canvas.style, {
		position: 'fixed',
		inset: '0',
		width: '100%',
		height: '100%',
		display: 'block'
	});

	function sizeCanvas() {
		const { width, height } = canvas.getBoundingClientRect();
		if (width < 1 || height < 1) {
			return;
		}

		const longSide = Math.max(width, height);
		const shortSide = Math.min(width, height);
		const hdScale = Math.max(hdLongSide / longSide, hdShortSide / shortSide);
		const limit = Math.min(maxSide / longSide, Math.sqrt(maxPixels / (width * height)));
		const scale = Math.min(Math.max(window.devicePixelRatio || 1, hdScale), limit);
		const renderWidth = Math.round(width * scale);
		const renderHeight = Math.round(height * scale);

		if (canvas.width !== renderWidth || canvas.height !== renderHeight) {
			canvas.width = renderWidth;
			canvas.height = renderHeight;
		}
	}

	new ResizeObserver(sizeCanvas).observe(canvas);
	window.addEventListener('resize', sizeCanvas);
	sizeCanvas();
})();
