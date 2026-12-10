# Choosing a locale for a request: the sources

**Researched 2026-11-16.** A reading list for the question the other documents in this directory measure: which signal should decide the language of a response — the URL, a stored preference, the `Accept-Language` header or the visitor's location — and who should be told that the response varies. It was gathered while settling two design questions in `localize_web`: whether `Localize.Plug.PutLocale` should declare `Vary` ([issue 28](https://github.com/elixir-localize/localize_web/issues/28), on [pull request 21](https://github.com/elixir-localize/localize_web/pull/21)), and whether a locale in the URL should win over one in the session.

Each entry says what the source holds, in a sentence or two. Every page was read at source on that date unless the entry says otherwise. The measurements themselves are in [web-localization-measurement.md](web-localization-measurement.md), and the reasons sites behave as they do are in [why-sites-geolocate.md](why-sites-geolocate.md) and [accept-language-hreflang-history.md](accept-language-hreflang-history.md).

## What the sources add up to

* **Nobody ranks the URL against a stored preference.** No RFC, W3C article or Google page read here addresses a URL that names one language and a cookie that names another. Every web framework checked puts the URL first.

* **Google does not say to ignore `Accept-Language`.** It says not to let the header, a cookie or the visitor's location change what a language-specific URL returns, and not to redirect between language versions. Its own posts accept a home page that chooses by browser settings, marked `x-default`.

* **Google's reasons are about crawling.** Googlebot sends no `Accept-Language` and crawls mostly from addresses in the United States. None of its pages cites research on users.

* **The W3C and most practitioners treat the header as the right first guess.** They agree that location is a poor guide to language and that the visitor must always be able to override the choice. They disagree on whether a home page may redirect.

* **Measured evidence is thin.** Sommers's crawl and our own measure what sites do. Nothing found measures how often the header matches the language a visitor wants.

## Measurement studies

* **[On the Characteristics of Language Tags on the Web](https://cs.colgate.edu/~jsommers/pubs/pam18.pdf)** — Joel Sommers, Colgate University, PAM 2018. The Alexa Top 1 Million home pages from six countries and two header settings: location visibly changes the language served, the header's effect is unclear, and 40 sites name `Accept-Language` in `Vary`. Compared with our measurement under "Prior work" in [web-localization-measurement.md](web-localization-measurement.md). The venue is taken from the file name; confirm it before citing.

* **[jsommers/weblingo](https://github.com/jsommers/weblingo)** — the crawler and analysis code for that paper. Named in the paper; the repository was not opened.

* **[An Empirical Study of Internationalization Failures in the Web](https://viterbi-web.usc.edu/~halfond/papers/alameer16icsme.pdf)** — Alameer and Halfond, ICSME 2016, with a [local copy](alameer-halfond-2016-internationalization-failures-in-the-web.pdf). Presentation failures in 449 internationalised sites; already cited in [why-sites-geolocate.md](why-sites-geolocate.md).

* **[Intent to Experiment: Reduce Accept-Language](https://groups.google.com/a/chromium.org/g/blink-dev/c/YTn8pqJDVBg/m/o8AAwSK3BgAJ)** — a Chromium `blink-dev` thread, reported to give 773 of 7,889 crawled top sites (9.8%) as responding to the header. Seen in a search summary only, and not read at source.

* **A vendor figure that could not be checked** — MotionPoint is reported to have found that nearly 20% of visitors sent to a localised site by geolocation preferred a different one. The page, `en.motionpoint.com/blog/empowering-users-is-key-to-improving-global-site-conversions-and-value`, did not resolve, so the figure, the sample and the method are all unverified.

## Google

* **[Managing multi-regional and multilingual sites](https://developers.google.com/search/docs/specialty/international/managing-multi-regional-sites)** — Google Search Central. A separate URL for each language version, in preference to cookies or browser settings; no automatic redirection on the visitor's perceived language; links between the language versions; no content adapted by IP analysis.

* **[How Google crawls locale-adaptive pages](https://developers.google.com/search/docs/specialty/international/locale-adaptive-pages)** — Google Search Central. Googlebot sends no `Accept-Language` and its addresses appear to be in the United States, with some crawling from elsewhere. Recommends separate locale URLs annotated with `hreflang`. Cookies are not mentioned.

* **[Tell Google about localized versions of your page](https://developers.google.com/search/docs/specialty/international/localized-versions)** — Google Search Central. `x-default` is the fallback when no language matches the visitor's browser setting; it was designed for language selector pages, and the guidelines name auto-redirecting home pages as a case for it.

* **[Introducing "x-default hreflang" for international landing pages](https://developers.google.com/search/blog/2013/04/x-default-hreflang-for-international-pages)** — Pierre Far, 2013-04-10. Applies `x-default` to home pages that redirect, and to those that alter their content by perceived location or by the `Accept-Language` header. Carries Google's "outdated" banner.

* **[Creating the right home page for your international users](https://developers.google.com/search/blog/2014/05/creating-right-homepage-for-your)** — Zineb Ait Bahajji and Gary Illyes, 2014-05-12. Three home page designs, unranked: the same content for everyone, a chooser, or redirecting or serving by location and language settings with a 302. Whichever is used: a URL for each version, `x-default` on the home page even when it redirects, a banner suggesting a better version, and a way to switch. Carries the same banner.

* **[Reduce fingerprinting in the Accept-Language header](https://github.com/explainers-by-googlers/reduce-accept-language)** — the Chrome explainer. The browser would send only the most preferred language and negotiate further on a mismatch. It describes itself as an early design sketch not approved to ship, and it argues for keeping the header on the first request. The [Chrome Platform Status entry](https://chromestatus.com/feature/5188040623390720) could not be read, so whether it has shipped is not established here.

## Standards

* **[RFC 9110 §12.1, Proactive Negotiation](https://www.rfc-editor.org/rfc/rfc9110.html#section-12.1)** — lists the disadvantages of choosing a representation from request headers: the server cannot know what is best, the headers cost bytes and privacy, the origin is harder to build, and shared caches can reuse less.

* **[RFC 9110 §12.4.1, Absence](https://www.rfc-editor.org/rfc/rfc9110.html#section-12.4.1)** and **[§12.5.4, Accept-Language](https://www.rfc-editor.org/rfc/rfc9110.html#section-12.5.4)** — an origin may honour a negotiation header or disregard it. Nothing obliges a server to follow `Accept-Language`.

* **[RFC 9110 §12.5.5, Vary](https://www.rfc-editor.org/rfc/rfc9110.html#section-12.5.5)** — `Vary` names the request fields that might have influenced the choice of response. An origin should send it on a cacheable response it wants reused selectively, and may leave it out where it judges the variance to matter less than the cost to caching.

* **[RFC 9110 §3.2, Representations](https://www.rfc-editor.org/rfc/rfc9110.html#section-3.2)** and **[§8.7, Content-Location](https://www.rfc-editor.org/rfc/rfc9110.html#section-8.7)** — one resource may have many representations, and `Content-Location` names the specific one a negotiated response returned. The RFC never ranks the target URI against a cookie when a language is chosen.

* **[RFC 9111 §4.1, Calculating Cache Keys with the Vary Header Field](https://www.rfc-editor.org/rfc/rfc9111.html#section-4.1)** — a cache must not reuse a stored response unless the fields `Vary` names match, and may normalise them only where the meaning is known to be identical.

* **[When to use language negotiation](https://www.w3.org/International/questions/qa-when-lang-neg)** — W3C Internationalization. Almost always, and never alone: let the visitor override it with controls that are plainly visible, and make an explicit choice stick.

* **[Guiding users to translated pages](https://www.w3.org/International/questions/qa-site-conneg)** — W3C Internationalization. Negotiate to the page that matches the browser's preferences, link every page to its other languages, and offer to remember a choice, which then overrides the browser's settings.

* **[Accept-Language used for locale setting](https://www.w3.org/International/questions/qa-accept-lang-locales)** — W3C Internationalization. Not a good idea alone: many people never change the default, the header often carries no region, and machines are borrowed. A reasonable starting point on first contact, provided the visitor can change it.

## Web frameworks: the URL against a stored preference

| Framework | Order | A visit to a localised URL rewrites the stored preference |
|---|---|---|
| Django | URL prefix, cookie, header, setting | No; only the language form does |
| Rails guide | URL usually first; no fixed rule | Not covered |
| Symfony | Route `_locale`, then session | Yes |
| next-intl | Path prefix, cookie, header, default | Yes |
| Next.js Pages Router | Detection at `/` only; cookie over header | Not stated |
| Nuxt i18n | Detection at `/` only by default | Not stated |
| `localize_web` | Route, path, query, session, header | Yes, through `Localize.Plug.PutSession` |

* **[Django: How Django discovers language preference](https://docs.djangoproject.com/en/stable/topics/i18n/translation/#how-django-discovers-language-preference)** — the middleware looks for the URL prefix first, then the language cookie, then `Accept-Language`, then the `LANGUAGE_CODE` setting. The `set_language` view writes the cookie, on a POST.

* **Django tickets [13217](https://code.djangoproject.com/ticket/13217), [15902](https://code.djangoproject.com/ticket/15902) and [27686](https://code.djangoproject.com/ticket/27686)** — the first objects that the locale middleware's `Vary: Cookie` breaks caching; the second moved the language out of the session into a cookie of its own; the third was closed twice with `Vary: Cookie` held to be correct.

* **[Rails Internationalization guide](https://guides.rubyonrails.org/i18n.html)** — §4. Prefers the locale in the path, says an explicit locale in the URL should override a stored preference in many applications, and treats the session, a cookie and the header as fallbacks.

* **Symfony: [Translations](https://symfony.com/doc/current/translation.html) and [Sessions](https://symfony.com/doc/current/session.html)** — recommends the locale in the URL; the sticky-locale example writes a route's `_locale` into the session and reads the session only when the route has none. Taken from a summarised read, so check the code sample before quoting it.

* **[Next.js: Internationalization, Pages Router](https://nextjs.org/docs/pages/guides/internationalization)** — detection is documented for the application root only; the `NEXT_LOCALE` cookie takes priority over the header there, and is set by the application's own switcher.

* **[next-intl: Middleware](https://next-intl.dev/docs/routing/middleware)** — a prefix in the path, then a cookie, then the header, then the default. Visiting a prefixed route takes precedence and updates the cookie.

* **[Nuxt i18n: Browser language detection](https://i18n.nuxtjs.org/docs/guide/browser-language-detection)** — redirecting on the root path only is the default and the recommended setting, so that crawlers and links reach the page they asked for; a cookie stops the redirect repeating.

## Practitioner articles

None of these presents data of its own.

* **[Designing a Perfect Language Selector UX](https://smashingmagazine.com/2022/05/designing-better-language-selector)** — Vitaly Friedman, Smashing Magazine, 2022-05-04. Nudge, do not redirect; let language, country and currency be chosen separately; prefer a non-modal prompt.

* **[The elusive perfect language switcher](https://dev.to/fastly/the-elusive-perfect-language-switcher-2mp9)** — Andrew Betts for Fastly, 2024-07-23. A saved choice first, then the browser's locale in preference to location; redirects the home page; normalises `Accept-Language` at the edge so far fewer variants are stored.

* **[Don't Guess My Language](https://vitonsky.net/blog/2025/05/17/language-detection/)** — 2025-05-17. Read the header, respect it and remember an override; location is for currency, shipping and law, never for language. Already cited in [why-sites-geolocate.md](why-sites-geolocate.md).

* **[Avoid automatic IP-based language redirects](https://specification.website/spec/i18n/avoid-auto-geo-redirects/)** — specification.website, updated 2026-05-29. Treats redirects by location and by header alike as an anti-pattern; a non-blocking banner is acceptable, and negotiating at the root is a soft default.

* **[Localization vs. Translation](https://routex.hexdocs.pm/localization_vs_translation.html)** — the Routex guide, v1.3.2, from the Elixir ecosystem. Language is not location; detect in order to suggest, and always let the visitor override.

## Vary and caches

* **[Cloudflare: Vary support](https://blog.cloudflare.com/vary-support/)** — 2026-09-22. `Vary` is ignored by default and honoured through a Cache Rule, which can normalise `Accept-Language` before the lookup and forwards the rewritten header to the origin. Its default normalisation strips the region, so `fr-FR` and `fr-CH` are cached and forwarded as `fr`.

* **[svground.fr/blog](https://svground.fr/blog/)** — articles on HTTP caching in Elixir by the author of `http_cache` and `plug_http_cache`, who raised issue 28. A shared cache inside the Phoenix pipeline, keyed on a request header the application derives before the cache plug.

* **What `localize_web` decided** — `Localize.Plug.PutLocale` declares the request headers it read, in a `vary` line of its own, and takes `vary: false` for an application that declares its own. Both are on `main` for 1.4.0. The declaration belongs to the origin and the key design to the cache.

## What is still missing

* **How often the header is right.** No study found compares `Accept-Language` with the language a visitor then chooses. A site with a language switcher and enough traffic holds that data.

* **Whether Chrome's reduction shipped.** The explainer says it is unapproved, and the status entry could not be read.

* **Sommers's reach with our method.** His crawl covered a million sites, ran no JavaScript and had no controls. Ours runs a browser and has controls, and covers 54 sites. Nobody has done both.
