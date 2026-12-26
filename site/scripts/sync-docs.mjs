// Copies the public docs from the repository into the site, so docs/*.md
// stays the only copy. Runs before `astro dev` and `astro build`.
// Only the files listed in PAGES are published: the git-ignored review and
// plan files in docs/ never reach the site, not even in a local build.
import { readdir, readFile, rm, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const site = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const repo = path.dirname(site);
const out = path.join(site, 'src/content/docs');
const base = '/omniwm-mullion';
const github = 'https://github.com/olujicz/omniwm-mullion/blob/main';

// Repository file -> page slug. Optional title replaces the file's own H1;
// optional section takes only part of the file (from that H2 to the next
// listed stop).
const PAGES = [
	{ file: 'README.md', slug: 'install', title: 'Install', from: '## Install', to: '## Help and docs', description: 'Install, update or remove Mullion in OmniWM, and approve the Mullion helper.' },
	{ file: 'styles/mullion/README.md', slug: 'bar', title: "What's on the bar", description: 'Overview of Mullion’s Liquid Glass capsules, clicks, gestures and keyboard shortcut commands.' },
	{ file: 'docs/options.md', slug: 'options', description: 'Configure Mullion widgets, workspace labels, bar edge placement and auto-hide.' },
	{ file: 'docs/ai-setup.md', slug: 'ai-setup', description: 'A prompt and instructions for an AI agent that configures Mullion: which files to edit, how to check them and what to leave to you.' },
	{ file: 'docs/shortcuts.md', slug: 'shortcuts', description: 'omniwmctl commands that open Mullion panels, join a meeting or mute the microphone from a key or script.' },
	{ file: 'docs/bar-size.md', slug: 'bar-size', description: 'Set Mullion bar width per display for Retina and 1x monitors.' },
	{ file: 'docs/optional-dependencies.md', slug: 'optional-dependencies', description: 'Optional tools for AirPods noise control, iOS and Logitech batteries, Hyper hints and Dimmerly.' },
	{ file: 'docs/batteries.md', slug: 'batteries', description: 'How Mullion shows Mac, Bluetooth, iPhone, iPad, Apple Watch and Logitech battery levels.' },
	{ file: 'docs/noise-control.md', slug: 'noise-control', description: 'Control AirPods Listening Mode and Conversation Awareness from Mullion’s sound panel.' },
	{ file: 'docs/players.md', slug: 'players', description: 'Control Spotifast, Spotify and Music from Mullion even while a video or call holds Now Playing.' },
	{ file: 'docs/dimmerly.md', slug: 'dimmerly', description: 'How Mullion connects to Dimmerly for external monitor brightness and stores its key.' },
	{ file: 'docs/known-issues.md', slug: 'known-issues', description: 'Known OmniWM limitations affecting Mullion and current workarounds.' },
	{ file: 'docs/upstream-bugs.md', slug: 'upstream-bugs', description: 'Detailed OmniWM bug reports and workarounds tracked by Mullion.' },
	{ file: 'CHANGELOG.md', slug: 'changelog', description: 'Release history and changes for Mullion.' },
	{ file: 'docs/credits.md', slug: 'credits', description: 'Credits, third-party tools and licences used by Mullion.' },
];
// README.md links into its own sections; they all land on the install page.
const slugOf = new Map(PAGES.map((p) => [p.file, p.slug]));

// llms.txt (https://llmstxt.org): an index of the docs for AI tools, linking
// to the Markdown on GitHub. Pages in LLMS_OPTIONAL can be skipped.
const LLMS_OPTIONAL = ['upstream-bugs', 'changelog', 'credits'];
function llmsTxt(titles) {
	const raw = github.replace('github.com', 'raw.githubusercontent.com').replace('/blob/', '/');
	const list = (pages) => pages.map((p) => `- [${titles.get(p.slug)}](${raw}/${p.file}): ${p.description}`).join('\n');
	const optional = (p) => LLMS_OPTIONAL.includes(p.slug);
	return `# Mullion

> A slim Liquid Glass bar style for OmniWM, the tiling window manager for macOS.

To configure Mullion for someone, read "${titles.get('ai-setup')}" first.

## Docs

${list(PAGES.filter((p) => !optional(p)))}

## Optional

${list(PAGES.filter(optional))}
`;
}

const isExternal = (target) => /^[a-z]+:|^#|^\//i.test(target);

function rewriteTarget(target, sourceFile, isImage) {
	// The style's README uses full GitHub links (Community shows it on its own).
	if (target.startsWith(github + '/')) {
		const [file, hash] = target.slice(github.length + 1).split('#');
		const slug = slugOf.get(file);
		return slug ? base + '/' + slug + '/' + (hash ? '#' + hash : '') : target;
	}
	if (isExternal(target)) return target;
	const [file, hash] = target.split('#');
	const resolved = path.posix.normalize(path.posix.join(path.posix.dirname(sourceFile), file));
	if (isImage) return path.posix.relative('site/src/content/docs', resolved);
	const slug = slugOf.get(resolved);
	if (slug) return base + '/' + slug + '/' + (hash ? '#' + hash : '');
	return github + '/' + resolved + (hash ? '#' + hash : '');
}

function convert(page, text) {
	if (page.from) {
		const start = text.indexOf(page.from);
		const end = text.indexOf(page.to, start);
		if (start < 0 || end < 0) throw new Error(`${page.file}: section ${page.from} not found`);
		text = text.slice(start, end);
		// Avoid duplicating the page H1 when the sliced section starts with the same H2.
		if (page.title && text.startsWith(`## ${page.title}\n`)) {
			text = text.slice(`## ${page.title}\n`.length);
		}
	}
	let title = page.title;
	const h1 = text.match(/^# (.+)\n/m);
	if (h1) {
		title ??= h1[1].trim();
		text = text.replace(h1[0], '');
	}
	if (!title) throw new Error(`${page.file}: no title`);
	if (/\]\(\/Users\//.test(text)) throw new Error(`${page.file}: links to a local path`);
	text = text
		.replace(/(!?)\[([^\]]*)\]\(([^)\s]+)\)/g, (_, bang, label, target) =>
			`${bang}[${label}](${rewriteTarget(target, page.file, bang === '!')})`)
		.replace(/<img src="([^"]+)"/g, (_, target) => `<img src="${rewriteTarget(target, page.file, true)}"`);
	const frontmatter = [
		`title: ${JSON.stringify(title)}`,
		`description: ${JSON.stringify(page.description)}`,
		`editUrl: ${github.replace('/blob/', '/edit/')}/${page.file}`,
	].join('\n');
	return `---\n${frontmatter}\n---\n\n${text.trim()}\n`;
}

// Generated pages are .md; hand-written ones (the landing page) are .mdx.
for (const name of await readdir(out)) {
	if (name.endsWith('.md')) await rm(path.join(out, name));
}
const titles = new Map();
for (const page of PAGES) {
	const text = await readFile(path.join(repo, page.file), 'utf8');
	titles.set(page.slug, page.title ?? text.match(/^# (.+)\n/m)?.[1].trim());
	await writeFile(path.join(out, page.slug + '.md'), convert(page, text));
}
await writeFile(path.join(site, 'public/llms.txt'), llmsTxt(titles));
console.log(`sync-docs: ${PAGES.length} pages and llms.txt`);
