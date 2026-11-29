# API fix
CI46276996549 failed KeyError diff. Official site download component https://github.com/Poly-Haven/polyhaven.com/blob/master/components/AssetPage/Download/Download.tsx uses Diffuse, nor_gl, Rough, Displacement. Resolve exact 1k PNG, lowercase aliases only; no wrong-resolution or DirectX fallback. Add offline key regression. Actual download and source bit depth still pending.
