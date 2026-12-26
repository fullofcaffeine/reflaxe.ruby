// Finds relative links in the tracked Markdown files whose file or heading does not exist.
//
// It reads no network: links with a scheme are skipped. Code blocks and inline code are not links.
// Heading anchors follow the rule of GitHub: lower case, punctuation removed, each space a hyphen,
// and `-1`, `-2` for a repeated heading.

const { execFileSync } = require("node:child_process");
const { existsSync, readFileSync } = require("node:fs");
const { dirname, join, normalize } = require("node:path");

const blank = (text) => text.replace(/[^\n]/g, " ");
const withoutBlocks = (text) => text.replace(/^[ \t]*(```|~~~)[\s\S]*?^[ \t]*\1/gm, blank);

function headingAnchors(text) {
  const anchors = new Set();
  const seen = new Map();
  const prose = withoutBlocks(text);
  for (const [, heading] of prose.matchAll(/^#{1,6}[ \t]+(.+?)[ \t]*#*$/gm)) {
    const anchor = heading
      .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
      .replace(/[`*]/g, "")
      .toLowerCase()
      .replace(/[^\p{L}\p{N}\s_-]/gu, "")
      .replace(/\s/g, "-");
    const count = seen.get(anchor) ?? 0;
    seen.set(anchor, count + 1);
    anchors.add(count === 0 ? anchor : `${anchor}-${count}`);
  }
  for (const [, id] of prose.matchAll(/\b(?:id|name)="([^"]+)"/g)) anchors.add(id);
  return anchors;
}

function relativeLinks(text) {
  const prose = withoutBlocks(text).replace(/`[^`\n]*`/g, blank);
  return [...prose.matchAll(/\]\(<?([^)\s>]+)>?(?:\s+"[^"]*")?\)|\b(?:src|href)="([^"]+)"/g)]
    .map((match) => ({ link: match[1] ?? match[2], line: prose.slice(0, match.index).split("\n").length }))
    .filter(({ link }) => !/^(?:[a-z][a-z+.-]*:|\/\/)/i.test(link));
}

// `files` are paths from `root`. Returns one message for each broken link.
function brokenLinks(root, files) {
  const read = (file) => readFileSync(join(root, file), "utf8");
  const anchorsOf = new Map();
  const problems = [];
  for (const file of files) {
    for (const { link, line } of relativeLinks(read(file))) {
      const [path, anchor] = link.split("#").map(decodeURIComponent);
      const target = path === "" ? file : normalize(join(dirname(file), path));
      if (!existsSync(join(root, target))) {
        problems.push(`${file}:${line} links to ${link}, and that file does not exist`);
      } else if (anchor && target.endsWith(".md")) {
        if (!anchorsOf.has(target)) anchorsOf.set(target, headingAnchors(read(target)));
        if (!anchorsOf.get(target).has(anchor)) problems.push(`${file}:${line} links to ${link}, and ${target} has no such heading`);
      }
    }
  }
  return problems;
}

function trackedMarkdown(root) {
  return execFileSync("git", ["ls-files", "-z", "--", "*.md"], { cwd: root, encoding: "utf8" })
    .split("\0")
    .filter((file) => file !== "" && !file.startsWith("vendor/") && existsSync(join(root, file)));
}

module.exports = { brokenLinks, trackedMarkdown };
