import { foldQuery } from 'lib/pdf_text';

const HEADING_RATIO = 1.12;
const OVERVIEW_TITLES = 8;
const MAX_WRAPPED_LINES = 3;

const words = (text) => foldQuery(text).replace(/[^\p{L}\p{N}]+/gu, ' ').trim();

function namesOf(title) {
  const whole = words(title);
  const parts = title.split(/\s+\/\s+/).map(words).filter((part) => part.length > 3 && part !== whole);
  return [{ text: whole, weight: 1 }, ...parts.map((text) => ({ text, weight: 0.7 }))].filter(({ text }) => text);
}

function linesOf(items) {
  const lines = [];
  let line = null;
  items.forEach((item) => {
    if (typeof item.str !== 'string') return;
    const y = item.transform[5];
    if (item.str.trim()) {
      const size = Math.hypot(item.transform[2], item.transform[3]);
      if (!line || Math.abs(line.y - y) > size / 2) {
        line = { raw: '', y, size, item };
        lines.push(line);
      }
      line.raw += item.str;
      line.size = Math.max(line.size, size);
    } else if (line) {
      line.raw += ' ';
    }
    if (item.hasEOL) line = null;
  });
  lines.forEach((each) => { each.text = words(each.raw); });
  return lines.filter((each) => each.text);
}

function bodySize(pages) {
  const letters = new Map();
  pages.flat().forEach(({ size, text }) => {
    const key = Math.round(size * 2) / 2;
    letters.set(key, (letters.get(key) || 0) + text.length);
  });
  return [...letters].sort((a, b) => b[1] - a[1])[0]?.[0] || 0;
}

function bestLine(lines, names, body) {
  let best = null;
  lines.forEach((line, index) => {
    let text = '';
    for (let end = index; end < Math.min(index + MAX_WRAPPED_LINES, lines.length); end++) {
      if (Math.abs(lines[end].size - line.size) > 0.5) break;
      text = `${text} ${lines[end].text}`.trim();
      names.forEach((name) => {
        const match = text === name.text ? 3 : text.startsWith(`${name.text} `) || text.endsWith(` ${name.text}`) ? 1.5 : 0;
        if (!match) return;
        const score = match * name.weight * (line.size >= body * HEADING_RATIO ? 3 : 1);
        if (!best || score > best.score) best = { item: line.item, size: line.size, score };
      });
    }
  });
  return best;
}

export function findSection(items, title) {
  const lines = linesOf(items);
  return bestLine(lines, namesOf(title), bodySize([lines]));
}

// El manual sigue el orden de la agenda: un título que se repite cada día se empareja en orden, sin volver atrás.
export function suggestPages(titles, pagesItems) {
  const pages = pagesItems.map(linesOf);
  const body = bodySize(pages);
  const scoresByTitle = new Map([...new Set(titles)].map((title) => {
    const names = namesOf(title);
    return [title, pages.map((lines) => bestLine(lines, names, body)?.score || 0)];
  }));
  pages.forEach((lines, page) => {
    const found = [...scoresByTitle.values()].filter((scores) => scores[page] > 0);
    if (found.length >= OVERVIEW_TITLES) found.forEach((scores) => { scores[page] = 0; });
  });

  let totals = pages.map(() => 0);
  const choices = titles.map((title) => {
    const scores = scoresByTitle.get(title);
    let best = 0;
    let from = 0;
    const cameFrom = [];
    totals = totals.map((total, page) => {
      if (total > best) [best, from] = [total, page];
      cameFrom.push(from);
      return best + scores[page];
    });
    return cameFrom;
  });

  let page = totals.indexOf(Math.max(...totals));
  const suggested = Array(titles.length).fill(null);
  for (let index = titles.length - 1; index >= 0; index--) {
    if (scoresByTitle.get(titles[index])[page] > 0) suggested[index] = page + 1;
    page = choices[index][page];
  }

  return suggested.map((found, index) => {
    if (found) return found;
    const scores = scoresByTitle.get(titles[index]);
    const best = Math.max(...scores);
    return best > 0 ? scores.indexOf(best) + 1 : null;
  });
}
