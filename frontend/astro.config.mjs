// @ts-check
import { defineConfig, envField } from 'astro/config';

export default defineConfig({
	env: {
		schema: {
			PUBLIC_API_BASE_URL: envField.string({
				context: 'client',
				access: 'public',
				url: true,
				default: 'https://plain-muffin-api.o1.btsolutions.co',
			}),
		},
	},
});
