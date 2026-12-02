// Winnow page script for instagram.com.
//
// The app injects this file at document start, in its own script world, after a line that sets
// `window.__winnowBoot = { config, css }`. Instagram's own scripts cannot see this world, but
// both worlds share the page (DOM), so marks and styles work.
//
// Rules of thumb:
// - Prefer link targets (href) and page structure over class names or visible text.
// - Never remove nodes. Mark them with data-winnow-hidden="<reason>" and let CSS hide them, so
//   Instagram's own code keeps working and a switch in Settings can show them again.
// - Text labels depend on the language. Keep them in the lists below.
(() => {
  'use strict';

  if (window.__winnow) {
    return;
  }
  if (!/(^|\.)instagram\.com$/.test(location.hostname)) {
    return;
  }

  const boot = window.__winnowBoot || {};
  let config = Object.assign(
    {
      forceFollowing: true,
      hideReels: true,
      hideExplore: true,
      hideSuggestions: true,
      hideSponsored: true,
      markSeen: true,
      flickMode: false,
    },
    boot.config || {},
  );
  // The "Seen before" card's look (screen-filling in flick mode) is fixed for the page load: a post
  // that changes height after Instagram measured it makes the feed jump (see `markAdded`). A change
  // of flick mode in Settings takes effect on the next page load.
  const flickCard = config.flickMode;

  // Exact labels, compared after trimming. Add more languages here when needed.
  const SUGGESTED_LABELS = new Set([
    'Suggested for you',
    'Suggested posts',
    'Suggested reels',
    'Vorschläge für dich',
    'Vorgeschlagen für dich',
    'Vorgeschlagene Beiträge',
    'Vorgeschlagene Reels',
    'Empfohlen für dich',
    'Suggestions pour vous',
    'Suggerimenti per te',
  ]);
  const SPONSORED_LABELS = new Set([
    'Sponsored',
    'Gesponsert',
    'Anzeige',
    'Sponsorisé',
    'Sponsorizzato',
    'Publicidad',
    'Patrocinado',
  ]);
  // The card above the first post the person saw before (see "seen posts" below): a title and a
  // second line.
  const SEEN_LINE_LABEL = 'Seen before';
  const SEEN_LINE_DETAIL = 'The new posts end here';
  const LANDMARKS = new Set(['HTML', 'BODY', 'MAIN', 'NAV', 'HEADER', 'FOOTER']);
  // A hidden block must stay small. A bigger block would likely hide real content.
  const MAX_BLOCK_TEXT = 1500;

  // Returns false when the app is not there to receive the message.
  const post = (message) => {
    try {
      window.webkit.messageHandlers.winnow.postMessage(message);
      return true;
    } catch (_) {
      // Not running inside the app (for example in a desktop browser while testing).
      return false;
    }
  };

  // Page types. Only some need special rules.
  const routeOf = (path) => {
    if (path === '/') {
      return 'home';
    }
    if (path === '/explore/') {
      return 'explore';
    }
    if (path.startsWith('/explore/')) {
      return 'explore-detail';
    }
    if (path.startsWith('/reels/')) {
      return 'reels';
    }
    if (/^\/([^/]+\/)?reel\//.test(path)) {
      return 'reel';
    }
    if (path.startsWith('/direct/')) {
      return 'direct';
    }
    return 'other';
  };
  const currentRoute = () =>
    routeOf(location.pathname.endsWith('/') ? location.pathname : location.pathname + '/');

  const setFlag = (name, on) => {
    const root = document.documentElement;
    if (!root) {
      return;
    }
    if (on) {
      root.setAttribute(name, '');
    } else {
      root.removeAttribute(name);
    }
  };

  const applyFlags = () => {
    const root = document.documentElement;
    if (!root) {
      return;
    }
    root.setAttribute('data-winnow-route', currentRoute());
    setFlag('data-winnow-hide-reels', config.hideReels);
    setFlag('data-winnow-hide-explore', config.hideExplore);
    setFlag('data-winnow-hide-suggestions', config.hideSuggestions);
    setFlag('data-winnow-hide-sponsored', config.hideSponsored);
    setFlag('data-winnow-mark-seen', config.markSeen);
    setFlag('data-winnow-flick-card', flickCard);
    setFlag('data-winnow-force-following', config.forceFollowing);
  };

  const ensureStyle = () => {
    if (!boot.css || document.getElementById('winnow-style')) {
      return;
    }
    const style = document.createElement('style');
    style.id = 'winnow-style';
    style.textContent = boot.css;
    (document.head || document.documentElement).appendChild(style);
  };

  const mark = (element, reason) => {
    if (element && element.getAttribute('data-winnow-hidden') !== reason) {
      element.setAttribute('data-winnow-hidden', reason);
    }
  };

  // A tab bar item is the link plus the wrappers that hold only this link.
  const navItemOf = (link) => {
    let item = link;
    while (
      item.parentElement &&
      !LANDMARKS.has(item.parentElement.tagName) &&
      item.parentElement.children.length === 1
    ) {
      item = item.parentElement;
    }
    return item;
  };

  const isMain = (element) => element.tagName === 'MAIN' || element.getAttribute('role') === 'main';

  // The smallest useful block around an element: grow while the parent holds no posts,
  // is not a page landmark, and has little text. In the home feed the block also stays below the
  // direct children of <main>: on an iPad, one of them holds both the column of posts and the
  // "Suggested for you" column, so the feed's title and loading state (or an empty feed) stay
  // visible before any post arrives. See `showPostsIn` for a block that grew around posts anyway.
  const blockOf = (element) => {
    const home = currentRoute() === 'home';
    let block = element;
    while (block.parentElement) {
      const parent = block.parentElement;
      if (
        LANDMARKS.has(parent.tagName) ||
        isMain(parent) ||
        (home && parent.parentElement && isMain(parent.parentElement)) ||
        parent.getAttribute('role') === 'dialog' ||
        parent.querySelector('article') ||
        (parent.textContent || '').length > MAX_BLOCK_TEXT
      ) {
        break;
      }
      block = parent;
    }
    return LANDMARKS.has(block.tagName) ? null : block;
  };

  // "Suggested for you" accounts always link to the full suggestions list.
  const PEOPLE_LINK = 'a[href^="/explore/people/"]';
  const hideSuggestedPeople = (link) => {
    const block = blockOf(link);
    if (block) {
      mark(block, 'suggestion');
    }
  };

  // Suggested accounts, and suggestion headings outside posts (for example in the activity list).
  // No headings in messages: a chat message may contain the same words.
  const hideSuggestions = (root) => {
    root.querySelectorAll(PEOPLE_LINK).forEach(hideSuggestedPeople);
    if (currentRoute() === 'direct') {
      return;
    }
    root.querySelectorAll('h2, h3, h4, span, div[role="heading"]').forEach((heading) => {
      if (heading.children.length > 0 || heading.closest('article, [data-winnow-hidden]')) {
        return;
      }
      if (!SUGGESTED_LABELS.has((heading.textContent || '').trim())) {
        return;
      }
      const block = blockOf(heading);
      if (block) {
        mark(block, 'suggestion');
      }
    });
  };

  // A block hidden around suggestions must never hold a post. A block is chosen while the page holds
  // no posts yet (Instagram draws the suggestions before the feed has loaded), so it can grow around
  // the place where the posts arrive later; on an iPad the whole feed stayed blank. When a post shows
  // up inside such blocks, they are shown again. Returns the outermost one, or null; the caller hides
  // the suggestions in it again (`hideSuggestions`), in smaller blocks that now stop at the posts.
  const SUGGESTION_BLOCK = '[data-winnow-hidden="suggestion"]';
  const showPostsIn = (post) => {
    let outermost = null;
    for (let up = post.parentElement?.closest(SUGGESTION_BLOCK); up; ) {
      up.removeAttribute('data-winnow-hidden');
      outermost = up;
      up = up.parentElement?.closest(SUGGESTION_BLOCK);
    }
    return outermost;
  };

  // The first photo or video of a post: a picture at least half as wide as the post. The author's
  // avatar in the header is much smaller.
  const mediaOf = (article) => {
    const width = article.getBoundingClientRect().width;
    for (const element of article.querySelectorAll('img, video')) {
      if (element.getBoundingClientRect().width >= width / 2) {
        return element;
      }
    }
    return null;
  };

  // The labels "Sponsored" and "Suggested for you" sit in the post header, next to the author. A
  // caption or a comment may hold the same words (a German caption often starts with "Anzeige"), so
  // only the header counts: everything before the first photo or video, or else the <header>
  // element. Returns null while neither is found (for example before the media is laid out).
  const headerTexts = (article) => {
    const media = mediaOf(article);
    const root = media ? article : article.querySelector('header');
    if (!root) {
      return null;
    }
    const texts = [];
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      if (media && !(media.compareDocumentPosition(node) & Node.DOCUMENT_POSITION_PRECEDING)) {
        break;
      }
      const text = node.nodeValue.trim();
      if (text.length > 0 && text.length < 40) {
        texts.push(text);
      }
    }
    return texts;
  };

  const textSeen = new WeakMap();

  // Posts the person scrolled past in the home feed. From the next page load on, a card ("Seen
  // before") sits above the first of them, so the person sees where the new posts end. The posts are
  // not hidden: Instagram loads the feed a page at a time, and behind the new posts a row of hidden
  // posts left the feed empty for half a minute while Instagram loaded them. Only post codes and a
  // day number are kept: in the page's own storage, and in the app, which shares them with the
  // person's other devices through iCloud (`SeenStore`) and passes them in as `boot.seen`.
  const SEEN_KEY = 'winnow.seenPosts';
  const SEEN_DAYS = 30;
  const SEEN_MAX = 3000;
  const POST_LINK = /^\/(?:[^/]+\/)?(?:p|reel)\/([A-Za-z0-9_-]+)\/?/;
  const today = () => Math.floor(Date.now() / 86400000);
  // Read once per page load: the page's own storage and the app's codes, with the later day for a
  // code in both. Entries older than SEEN_DAYS are dropped here, so they never count.
  const readSeen = () => {
    const oldest = today() - SEEN_DAYS;
    const seen = {};
    const add = (value) => {
      if (!value || typeof value !== 'object' || Array.isArray(value)) {
        return;
      }
      Object.entries(value).forEach(([code, day]) => {
        if (typeof day === 'number' && day >= oldest && !(seen[code] >= day)) {
          seen[code] = day;
        }
      });
    };
    try {
      add(JSON.parse(localStorage.getItem(SEEN_KEY) || '{}'));
    } catch (_) {
      // Storage is blocked or holds something else. The app's codes still count.
    }
    add(boot.seen);
    return seen;
  };
  const seenPosts = readSeen();
  const seenBefore = new Set(Object.keys(seenPosts));
  const saveSeen = () => {
    const entries = Object.entries(seenPosts);
    if (entries.length > SEEN_MAX) {
      // Keep the newest; on a tie the smaller code, as the app does (`SeenPosts.pruned`).
      entries
        .sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0))
        .slice(SEEN_MAX)
        .forEach(([code]) => delete seenPosts[code]);
    }
    try {
      localStorage.setItem(SEEN_KEY, JSON.stringify(seenPosts));
    } catch (_) {
      // Storage is full or blocked. The feed still works, without the line.
    }
  };

  // The post's own address, from its link to the post (the one around the time, if there is one).
  // A post element keeps its address, so it is looked up once.
  const postCodes = new WeakMap();
  const postCode = (article) => {
    if (postCodes.has(article)) {
      return postCodes.get(article);
    }
    const time = article.querySelector('a[href] time');
    const links = [
      time && time.closest('a[href]'),
      ...article.querySelectorAll('a[href*="/p/"], a[href*="/reel/"]'),
    ];
    for (const link of links) {
      const match = link && POST_LINK.exec(link.getAttribute('href') || '');
      if (match) {
        postCodes.set(article, match[1]);
        return match[1];
      }
    }
    return null;
  };

  // Why each post that was hidden on this page load was hidden, by post code, so the post is hidden
  // again at once when Instagram adds it again.
  const hiddenPosts = new Map();

  // The card fills the screen between Instagram's bars, so in flick mode it is a stop of its own (see
  // `postPositions`). Its height is set once, before the first post gets the card (see `flickCard`).
  let seenCardSized = false;
  const sizeSeenCard = () => {
    if (seenCardSized) {
      return;
    }
    seenCardSized = true;
    const insets = chromeInsets();
    const height = Math.max(240, Math.round(window.innerHeight - insets.top - insets.bottom));
    document.documentElement.style.setProperty('--winnow-seen-card-height', height + 'px');
  };

  // The first post in the feed on this page load that was seen before; the line sits above it.
  // Instagram adds posts in the order of the feed, so the first one found is the first in the feed.
  // It is chosen once, so the line never moves to another post while the person scrolls, unless
  // that post turns out to be an ad or a suggestion and is hidden.
  let seenLine = null;

  const hidePost = (article, reason) => {
    mark(article, reason);
    const code = postCode(article);
    if (code) {
      hiddenPosts.set(code, reason);
    }
    if (code !== null && code === seenLine) {
      // A hidden post cannot show the line; the next seen post takes it.
      seenLine = null;
      document
        .querySelectorAll('[data-winnow-seen-line]')
        .forEach((element) => element.removeAttribute('data-winnow-seen-line'));
    }
  };

  // Hides a post that was hidden already on this page load, and puts the line above the first post
  // that was seen before.
  const markKnownPost = (article) => {
    const code = postCode(article);
    if (!code) {
      return;
    }
    const reason = hiddenPosts.get(code);
    if (reason) {
      mark(article, reason);
      return;
    }
    if (!config.markSeen || currentRoute() !== 'home') {
      return;
    }
    if (seenLine === null && seenBefore.has(code) && !article.hasAttribute('data-winnow-hidden')) {
      seenLine = code;
    }
    if (code === seenLine && !article.hasAttribute('data-winnow-seen-line')) {
      sizeSeenCard();
      article.setAttribute('data-winnow-seen-line', '');
    }
  };

  // Ads and suggested posts, by the labels in the post header. Checked again only when the post's
  // text changed.
  const hideByLabel = (article) => {
    const length = (article.textContent || '').length;
    if (textSeen.get(article) === length) {
      return;
    }
    const texts = headerTexts(article);
    if (!texts) {
      return;
    }
    textSeen.set(article, length);
    if (texts.some((text) => SUGGESTED_LABELS.has(text))) {
      hidePost(article, 'suggestion');
    } else if (texts.some((text) => SPONSORED_LABELS.has(text))) {
      hidePost(article, 'sponsored');
    }
  };

  // Everything Winnow decides about one post: ads and suggestions first, so a hidden post never
  // takes the line.
  const classifyPost = (article) => {
    hideByLabel(article);
    markKnownPost(article);
  };

  // A post inside another post (for example a shared post) belongs to the outer one.
  const outerPost = (element) => {
    let outer = element;
    for (let up = outer.parentElement; up; up = up.parentElement) {
      if (up.tagName === 'ARTICLE') {
        outer = up;
      }
    }
    return outer;
  };

  // Marks known posts and suggested accounts the moment Instagram adds them, before the page is drawn
  // again. Instagram keeps only a few posts in the page: it removes posts far above the screen, adds
  // them again on the way back up, and remembers how tall each one was. A post that was drawn at
  // another height even for one frame, and was hidden (or got the line) only later, put that memory
  // out of step, and the feed jumped by whole posts (often to the top). A mutation observer runs
  // before the next frame; the scan runs later.
  const markAdded = (records) => {
    const posts = new Set();
    for (const record of records) {
      for (const node of record.addedNodes) {
        if (!(node instanceof Element)) {
          continue;
        }
        const people = node.matches(PEOPLE_LINK) ? [node] : node.querySelectorAll(PEOPLE_LINK);
        for (const link of people) {
          hideSuggestedPeople(link);
        }
        const own = node.closest('article');
        for (const article of own ? [own] : node.getElementsByTagName('article')) {
          posts.add(outerPost(article));
        }
      }
    }
    posts.forEach((post) => {
      const shown = showPostsIn(post);
      if (shown) {
        hideSuggestions(shown);
      }
      classifyPost(post);
    });
  };

  const scan = () => {
    ensureStyle();
    applyFlags();

    document
      .querySelectorAll('a[href="/reels/"]')
      .forEach((link) => mark(navItemOf(link), 'reels'));

    const articles = topLevelArticles();
    articles.forEach(showPostsIn);
    hideSuggestions(document);

    // Most posts are classified as they arrive (`markAdded`); this catches a post whose header or
    // link to itself came later.
    articles.forEach(classifyPost);

    // Stop sound from the reels feed while the app leaves it.
    if (config.hideReels && currentRoute() === 'reels') {
      document.querySelectorAll('video').forEach((video) => video.pause());
    }

    // The title of the Following feed is a link back to the "For you" feed, with a back arrow (in the
    // top bar on a phone, above the posts on an iPad). Winnow never shows that feed: a tap on the
    // title scrolls to the top (see the click handler), so the arrow is hidden.
    const backArrows =
      currentRoute() === 'home' ? document.querySelectorAll('a[href="/?variant=home"] svg') : [];
    backArrows.forEach((svg) => {
      const wrapper = svg.parentElement;
      const onlyChild = wrapper && wrapper.children.length === 1 && !wrapper.matches('a');
      mark(onlyChild ? wrapper : svg, 'back');
    });

    markFeed(articles);
  };

  const topLevelArticles = () =>
    [...document.querySelectorAll('article')].filter((article) => outerPost(article) === article);

  // The app shows the stories tray in a room above the feed. The room is a margin on the list that
  // holds the posts, not on the first post: Instagram keeps only a few posts in the page and
  // removes the ones far above the screen, so the first post in the page is often not the first
  // post of the feed.
  const feedList = (articles) => {
    if (currentRoute() !== 'home') {
      return null;
    }
    if (articles.length === 0) {
      return null;
    }
    let list = articles[0].parentElement;
    const last = articles[articles.length - 1];
    while (list && !list.contains(last)) {
      list = list.parentElement;
    }
    return list && list !== document.body && list !== document.documentElement ? list : null;
  };

  // A dialog (a menu or a sheet) covers the page. The stories tray is a native view above the page,
  // so the app hides it while a dialog is open.
  const isDialogOpen = () =>
    [...document.querySelectorAll('[role="dialog"], [aria-modal="true"], dialog[open]')].some(
      (element) => {
        const rect = element.getBoundingClientRect();
        return (
          rect.width > 0 && rect.height > 0 && getComputedStyle(element).visibility !== 'hidden'
        );
      },
    );
  let dialogWasOpen = false;
  // Where the room for the tray was last reported. Content above the feed can change size (for
  // example when the back arrow is hidden), and then the app must place the tray again.
  let lastRoomTop = null;
  let lastList = null;
  // Where the posts were last reported, so flick mode never stops at a place where a post used to be.
  let lastPosts = '';

  // The room for the tray as the page draws it: the list's top margin (see winnow.css).
  const roomHeight = (list) => (list ? parseFloat(getComputedStyle(list).marginTop) || 0 : 0);

  const roomOf = (list) => {
    if (!list) {
      return null;
    }
    const rect = list.getBoundingClientRect();
    return {
      top: rect.top + window.scrollY - roomHeight(list),
      left: rect.left,
      width: rect.width,
    };
  };

  // Scroll anchoring is off in the feed (winnow.css), so when something above the list of posts
  // changes size while the list is above the screen, this keeps the posts on screen where they are.
  const keepPostsInPlace = (listWasAbove, change) => {
    if (listWasAbove && change !== 0) {
      window.scrollBy(0, change);
    }
  };

  const markFeed = (articles = topLevelArticles()) => {
    const list = feedList(articles);
    let changed = false;
    const dialogOpen = isDialogOpen();
    if (dialogOpen !== dialogWasOpen) {
      dialogWasOpen = dialogOpen;
      changed = true;
    }
    document.querySelectorAll('[data-winnow-feed]').forEach((element) => {
      if (element !== list) {
        element.removeAttribute('data-winnow-feed');
        changed = true;
      }
    });
    if (list && !list.hasAttribute('data-winnow-feed')) {
      list.setAttribute('data-winnow-feed', '');
      changed = true;
    }
    const room = roomOf(list);
    const roomTop = room ? Math.round(room.top) : null;
    if (roomTop !== lastRoomTop) {
      // Content above the feed changed size.
      if (list !== null && list === lastList && lastRoomTop !== null && roomTop !== null) {
        keepPostsInPlace(list.getBoundingClientRect().top < 0, roomTop - lastRoomTop);
      }
      lastRoomTop = roomTop;
      changed = true;
    }
    lastList = list;
    if (config.flickMode) {
      const posts = postPositions(articles)
        .map((p) => Math.round(p.top) + ':' + Math.round(p.height))
        .join(',');
      if (posts !== lastPosts) {
        lastPosts = posts;
        changed = true;
      }
    }
    if (changed) {
      // With the layout, so the app need not ask for it.
      post({ type: 'layoutChanged', layout: layout(articles) });
    }
  };

  let scanTimer = null;
  const scheduleScan = () => {
    if (scanTimer !== null) {
      return;
    }
    scanTimer = setTimeout(() => {
      scanTimer = null;
      scan();
    }, 100);
  };

  // The Home tab and the logo link to "/" (the "For you" feed). Open the Following feed instead.
  window.addEventListener(
    'click',
    (event) => {
      if (!config.forceFollowing || event.defaultPrevented) {
        return;
      }
      const link = event.target instanceof Element ? event.target.closest('a[href]') : null;
      if (!link) {
        return;
      }
      const url = new URL(link.getAttribute('href'), location.href);
      const variant = url.searchParams.get('variant');
      if (url.origin !== location.origin || url.pathname !== '/') {
        return;
      }
      if (variant === 'following' || variant === 'favorites') {
        return;
      }
      event.preventDefault();
      event.stopImmediatePropagation();
      if (location.pathname === '/') {
        window.scrollTo({ top: 0, behavior: 'smooth' });
      } else if (!post({ type: 'home' })) {
        // The app goes back to the feed in the history, so the feed keeps its place. A new load
        // starts at the top; it is only the fallback outside the app.
        location.assign('/?variant=following');
      }
    },
    true,
  );

  // Fixed bars cover the top and bottom of the page. Find their height at the screen edges.
  const fixedAncestor = (element) => {
    for (let node = element; node && node !== document.body; node = node.parentElement) {
      const position = getComputedStyle(node).position;
      if (position === 'fixed' || position === 'sticky') {
        return node;
      }
    }
    return null;
  };
  const topInset = () => {
    const top = fixedAncestor(document.elementFromPoint(Math.round(window.innerWidth / 2), 1));
    return top ? Math.max(0, top.getBoundingClientRect().bottom) : 0;
  };
  const chromeInsets = () => {
    const x = Math.round(window.innerWidth / 2);
    const bottom = fixedAncestor(document.elementFromPoint(x, window.innerHeight - 2));
    return {
      top: topInset(),
      bottom: bottom ? Math.max(0, window.innerHeight - bottom.getBoundingClientRect().top) : 0,
    };
  };

  // A post counts as seen once its end went above the top bar. Checked at most once a second while
  // the page scrolls; each post is recorded once per page load.
  const recorded = new WeakSet();
  const recordSeen = () => {
    if (!config.markSeen || currentRoute() !== 'home') {
      return;
    }
    const top = topInset();
    const fresh = {};
    let changed = false;
    topLevelArticles().forEach((article) => {
      if (recorded.has(article) || article.hasAttribute('data-winnow-hidden')) {
        return;
      }
      const rect = article.getBoundingClientRect();
      if (rect.height <= 40 || rect.bottom > top + 4) {
        return;
      }
      const code = postCode(article);
      if (code) {
        recorded.add(article);
        seenPosts[code] = today();
        fresh[code] = seenPosts[code];
        changed = true;
      }
    });
    if (changed) {
      saveSeen();
      post({ type: 'seen', posts: fresh });
    }
  };
  let seenTimer = null;
  window.addEventListener(
    'scroll',
    (event) => {
      if (!event.isTrusted || seenTimer !== null) {
        return;
      }
      seenTimer = setTimeout(() => {
        seenTimer = null;
        recordSeen();
      }, 1000);
    },
    { passive: true },
  );

  // The height of the "Seen before" card on a post, with its margins, or 0.
  const seenCardHeight = (article) => {
    if (!config.markSeen || !article.hasAttribute('data-winnow-seen-line')) {
      return 0;
    }
    const card = getComputedStyle(article, '::before');
    return (
      (parseFloat(card.height) || 0) +
      (parseFloat(card.marginTop) || 0) +
      (parseFloat(card.marginBottom) || 0)
    );
  };

  // Post positions in the page, for flick mode. In flick mode the "Seen before" card is a stop of
  // its own, before the post it sits on.
  const postPositions = (articles) => {
    const posts = [];
    if (currentRoute() === 'home') {
      articles.forEach((article) => {
        const rect = article.getBoundingClientRect();
        if (rect.height <= 40) {
          return;
        }
        const top = rect.top + window.scrollY;
        const card = flickCard ? seenCardHeight(article) : 0;
        if (card > 40 && card < rect.height - 40) {
          posts.push({ top, height: card });
          posts.push({ top: top + card, height: rect.height - card });
        } else {
          posts.push({ top, height: rect.height });
        }
      });
    }
    return posts;
  };

  // The feed layout for flick mode and the stories tray. The app asks for it when a drag starts and
  // whenever the page reports a change.
  const layout = (articles = topLevelArticles()) => {
    const route = currentRoute();
    const posts = postPositions(articles);
    const insets = chromeInsets();
    const stories = route === 'home' ? roomOf(document.querySelector('[data-winnow-feed]')) : null;
    return JSON.stringify({
      route,
      posts,
      topInset: insets.top,
      bottomInset: insets.bottom,
      stories,
      dialogOpen: isDialogOpen(),
    });
  };

  // Makes room for the stories tray above the feed. Returns the new layout.
  const setStoriesSpace = (height) => {
    const pixels = Math.max(0, Math.round(Number(height) || 0));
    const list = document.querySelector('[data-winnow-feed]');
    const listWasAbove = list !== null && list.getBoundingClientRect().top < 0;
    const before = roomHeight(list);
    document.documentElement.style.setProperty('--winnow-stories-space', pixels + 'px');
    setFlag('data-winnow-stories', pixels > 0);
    markFeed();
    if (document.querySelector('[data-winnow-feed]') === list) {
      keepPostsInPlace(listWasAbove, roomHeight(list) - before);
    }
    return layout();
  };

  const configure = (next) => {
    config = Object.assign(config, next || {});
    scan();
  };

  window.__winnow = { configure, layout, scan, setStoriesSpace, version: 1 };

  const start = () => {
    document.documentElement.style.setProperty(
      '--winnow-seen-label',
      JSON.stringify(SEEN_LINE_LABEL),
    );
    document.documentElement.style.setProperty(
      '--winnow-seen-detail',
      JSON.stringify(SEEN_LINE_DETAIL),
    );
    scan();
    new MutationObserver((records) => {
      markAdded(records);
      scheduleScan();
    }).observe(document.documentElement, {
      childList: true,
      subtree: true,
    });
    window.addEventListener('popstate', scheduleScan);
    post({ type: 'ready', route: currentRoute() });
    // Codes the app's copy lacks (from before the app kept them, or not reported yet) go to the app.
    const appSeen = boot.seen || {};
    const missing = Object.fromEntries(
      Object.entries(seenPosts).filter(([code, day]) => !(appSeen[code] >= day)),
    );
    if (Object.keys(missing).length > 0) {
      post({ type: 'seen', posts: missing });
    }
  };

  if (document.documentElement) {
    start();
  } else {
    document.addEventListener('DOMContentLoaded', start, { once: true });
  }
})();
