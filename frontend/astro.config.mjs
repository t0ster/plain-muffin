// @ts-check
import { defineConfig, envField } from 'astro/config';

// https://astro.build/config
export default defineConfig({
	env: {
		schema: {
			// Base URL of the FastAPI service on k3s. Inlined at build time (set it in the build env / CI).
			PUBLIC_API_BASE_URL: envField.string({
				context: 'client',
				access: 'public',
				url: true,
				default: 'https://plain-muffin-api.o1.btsolutions.co',
			}),
		},
	},
});
