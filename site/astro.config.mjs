// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import { readFileSync } from 'node:fs';

// The latest version, from the first version heading in CHANGELOG.md
// ("Unreleased" may come before it).
const version = readFileSync(new URL('../CHANGELOG.md', import.meta.url), 'utf8').match(/^## (\d\S*)/m)?.[1];
const preview = 'https://raw.githubusercontent.com/olujicz/omniwm-mullion/main/styles/mullion/previews/panels.png';

export default defineConfig({
	site: 'https://olujicz.github.io',
	base: '/omniwm-mullion',
	devToolbar: { enabled: false },
	// The pages show screenshots that live beside the style, outside site/.
	vite: { server: { fs: { allow: ['..'] } } },
	integrations: [
		starlight({
			title: 'Mullion',
			logo: { src: './src/assets/logo.svg' },
			favicon: '/favicon.svg',
			head: [
				{ tag: 'meta', attrs: { name: 'theme-color', media: '(prefers-color-scheme: light)', content: '#f6f7f9' } },
				{ tag: 'meta', attrs: { name: 'theme-color', media: '(prefers-color-scheme: dark)', content: '#0b0c10' } },
				{ tag: 'meta', attrs: { property: 'og:image', content: preview } },
				{ tag: 'meta', attrs: { property: 'og:image:alt', content: 'Control Center and System Stats in Dark Mode, and the calendar in Light Mode, open beside the Mullion bar' } },
				{ tag: 'meta', attrs: { name: 'twitter:card', content: 'summary_large_image' } },
				{ tag: 'meta', attrs: { name: 'twitter:image', content: preview } },
			],
			description: 'A slim Liquid Glass bar for OmniWM, in native macOS colours.',
			social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/olujicz/omniwm-mullion' }],
			lastUpdated: false,
			components: {
				ThemeProvider: './src/components/ThemeProvider.astro',
				ThemeSelect: './src/components/ThemeSelect.astro',
				Footer: './src/components/Footer.astro',
			},
			customCss: ['./src/styles/macos.css'],
			expressiveCode: {
				themes: ['github-dark-default', 'github-light-default'],
				styleOverrides: {
					borderRadius: '12px',
					borderColor: 'var(--m-border)',
					codeBackground: 'var(--m-code-bg)',
					codeFontSize: '0.84rem',
					codeLineHeight: '1.6',
					frames: {
						editorBackground: 'var(--m-code-bg)',
						editorTabBarBackground: 'var(--m-code-header-bg)',
						editorTabBarBorderBottomColor: 'var(--m-border)',
						editorActiveTabBackground: 'var(--m-code-bg)',
						editorActiveTabIndicatorBottomColor: 'var(--sl-color-accent)',
						terminalBackground: 'var(--m-code-bg)',
						terminalTitlebarBackground: 'var(--m-code-header-bg)',
						terminalTitlebarBorderBottomColor: 'var(--m-border)',
						frameBoxShadowCssValue: 'var(--m-shadow-sm)',
						tooltipSuccessBackground: 'var(--sl-color-accent)',
						tooltipSuccessForeground: '#ffffff',
					},
				},
			},
			sidebar: [
				{ label: 'Get started', items: ['install', 'bar'] },
				{ label: 'Set up', items: ['options', 'ai-setup', 'shortcuts', 'bar-size', 'optional-dependencies'] },
				{ label: 'Features', items: ['batteries', 'noise-control', 'players', 'dimmerly'] },
				{ label: 'Help', items: ['known-issues', 'upstream-bugs'] },
				{ label: 'Project', items: [{ slug: 'changelog', badge: version }, 'credits'] },
			],
		}),
	],
});
