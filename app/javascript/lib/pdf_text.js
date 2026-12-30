let loadingPdfjs;
export const loadPdfjs = () => (loadingPdfjs ||= import('pdfjs-dist'));

// NFKD también abre ligaduras como «ﬁ».
const fold = (text) => text.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
export const foldQuery = (text) => fold(text).replace(/\s+/g, ' ').trim();

export function indexPage(items) {
  let text = '';
  const map = [];
  const add = (char, item, offset) => {
    if (/\s/.test(char)) {
      if (text === '' || text.endsWith(' ')) return;
      char = ' ';
    }
    text += char;
    map.push([item, offset]);
  };
  items.forEach((item, index) => {
    if (typeof item.str !== 'string') return;
    for (let offset = 0; offset < item.str.length; offset++) {
      for (const char of fold(item.str[offset])) add(char, index, offset);
    }
    if (item.hasEOL) add(' ', index, item.str.length);
  });
  return { items, text, map };
}
