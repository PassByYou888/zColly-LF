// collyworker is the Go worker behind zColly-LF. It uses gocolly/colly to
// fetch, crawl, extract, audit, inspect robots.txt, build sitemaps and collect
// contacts from real web pages. One JSON request on stdin -> one JSON result on stdout.
package main

import (
	"encoding/json"
	"fmt"
	"io"
	"net/url"
	"os"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/gocolly/colly/v2"
	"github.com/PuerkitoBio/goquery"
)

type FieldRule struct {
	Name     string `json:"name"`
	Selector string `json:"selector"`
	Attr     string `json:"attr"`
	All      bool   `json:"all"`
}

type ExtractRules struct {
	RowSelector string      `json:"row_selector"`
	Fields      []FieldRule `json:"fields"`
}

type Options struct {
	Mode            string         `json:"mode"`
	URL             string         `json:"url"`
	URLs            []string       `json:"urls"`
	StartURLs       []string       `json:"start_urls"`
	URLsToTest      []string       `json:"urls_to_test"`
	MaxDepth        int            `json:"max_depth"`
	MaxPages        int            `json:"max_pages"`
	SameDomain      *bool          `json:"same_domain"`
	AllowedDomains  []string       `json:"allowed_domains"`
	DelayMs         int            `json:"delay_ms"`
	Parallelism     int            `json:"parallelism"`
	TimeoutMs       int            `json:"timeout_ms"`
	UserAgent       string         `json:"user_agent"`
	IncludePattern  string         `json:"include_pattern"`
	ExcludePattern  string         `json:"exclude_pattern"`
	Rules           *ExtractRules  `json:"rules"`
	IncludeText     bool           `json:"include_text"`
}

type Page struct {
	URL          string `json:"url"`
	Depth        int    `json:"depth"`
	Status       int    `json:"status"`
	Title        string `json:"title"`
	ContentType  string `json:"content_type"`
	TextLen      int    `json:"text_len"`
	TextExcerpt  string `json:"text_excerpt"`
	LinksCount   int    `json:"links_count"`
	ElapsedMs    int64  `json:"elapsed_ms"`
	Error        string `json:"error,omitempty"`
}

type Link struct {
	Source   string `json:"source,omitempty"`
	URL      string `json:"url"`
	Text     string `json:"text,omitempty"`
	Internal bool   `json:"internal"`
}

type CrawlResult struct {
	OK             bool           `json:"ok"`
	Mode           string         `json:"mode"`
	StartURLs      []string       `json:"start_urls"`
	Pages          []Page         `json:"pages"`
	Links          []Link         `json:"links,omitempty"`
	TotalPages     int            `json:"total_pages"`
	PagesOK        int            `json:"pages_ok"`
	PagesError     int            `json:"pages_error"`
	TotalLinks     int            `json:"total_links"`
	InternalLinks  int            `json:"internal_links"`
	ExternalLinks  int            `json:"external_links"`
	MaxDepthSeen   int            `json:"max_depth_seen"`
	ElapsedMs      int64          `json:"elapsed_ms"`
	Error          string         `json:"error,omitempty"`
}

type FetchResult struct {
	OK          bool   `json:"ok"`
	Mode        string `json:"mode"`
	URL         string `json:"url"`
	FinalURL    string `json:"final_url"`
	Status      int    `json:"status"`
	ContentType string `json:"content_type"`
	Title       string `json:"title"`
	Description string `json:"description"`
	Lang        string `json:"lang"`
	TextLen     int    `json:"text_len"`
	Text        string `json:"text"`
	HTMLLen     int    `json:"html_len"`
	LinksCount  int    `json:"links_count"`
	Links       []Link `json:"links"`
	ElapsedMs   int64  `json:"elapsed_ms"`
	Error       string `json:"error,omitempty"`
}

type ExtractField struct {
	Name   string `json:"name"`
	Value  string `json:"value"`
	Values []string `json:"values,omitempty"`
}

type ExtractRow struct {
	Fields []ExtractField `json:"fields"`
	Map    map[string]string `json:"map"`
}

type ExtractResult struct {
	OK        bool         `json:"ok"`
	Mode      string       `json:"mode"`
	URL       string       `json:"url"`
	FinalURL  string       `json:"final_url"`
	Status    int          `json:"status"`
	Title     string       `json:"title"`
	Columns   []string     `json:"columns"`
	Rows      []ExtractRow `json:"rows"`
	RowCount  int          `json:"row_count"`
	ElapsedMs int64        `json:"elapsed_ms"`
	Error     string       `json:"error,omitempty"`
}

type AuditItem struct {
	URL              string   `json:"url"`
	FinalURL         string   `json:"final_url"`
	OK               bool     `json:"ok"`
	Status           int      `json:"status"`
	ContentType      string   `json:"content_type"`
	ElapsedMs        int64    `json:"elapsed_ms"`
	Title            string   `json:"title"`
	MetaDescription  string   `json:"meta_description"`
	Canonical        string   `json:"canonical"`
	OGTitle          string   `json:"og_title"`
	OGImage          string   `json:"og_image"`
	Lang             string   `json:"lang"`
	H1Count          int      `json:"h1_count"`
	H1s              []string `json:"h1s"`
	ImgCount         int      `json:"img_count"`
	ImgMissingAlt    int      `json:"img_missing_alt"`
	LinkCount        int      `json:"link_count"`
	InternalLinks    int      `json:"internal_links"`
	ExternalLinks    int      `json:"external_links"`
	WordCount        int      `json:"word_count"`
	Bytes            int      `json:"bytes"`
	Error            string   `json:"error,omitempty"`
}

type AuditResult struct {
	OK        bool        `json:"ok"`
	Mode      string      `json:"mode"`
	Items     []AuditItem `json:"items"`
	Count     int         `json:"count"`
	OKCount   int         `json:"ok_count"`
	ErrCount  int         `json:"error_count"`
	ElapsedMs int64       `json:"elapsed_ms"`
}

type RobotsRule struct {
	Agent string `json:"agent"`
	Allow bool   `json:"allow"`
	Path  string `json:"path"`
}

type RobotsCheck struct {
	URL     string `json:"url"`
	Allowed bool   `json:"allowed"`
	Rule    string `json:"rule"`
}

type RobotsResult struct {
	OK         bool          `json:"ok"`
	Mode       string        `json:"mode"`
	URL        string        `json:"url"`
	RobotsURL  string        `json:"robots_url"`
	Status     int           `json:"status"`
	Found      bool          `json:"found"`
	Content    string        `json:"content"`
	Rules      []RobotsRule  `json:"rules"`
	Sitemaps   []string      `json:"sitemaps"`
	Checked    []RobotsCheck `json:"checked"`
	ElapsedMs  int64         `json:"elapsed_ms"`
}

type SitemapResult struct {
	OK         bool    `json:"ok"`
	Mode       string  `json:"mode"`
	XML        string  `json:"xml"`
	URLCount   int     `json:"url_count"`
	URLs       []string `json:"urls"`
	Pages      []Page  `json:"pages"`
	TotalPages int     `json:"total_pages"`
	ElapsedMs  int64   `json:"elapsed_ms"`
}

type ContactResult struct {
	OK              bool     `json:"ok"`
	Mode            string   `json:"mode"`
	StartURLs       []string `json:"start_urls"`
	PagesScanned    int      `json:"pages_scanned"`
	Emails          []string `json:"emails"`
	Assets          []Link   `json:"assets"`
	SocialLinks     []Link   `json:"social_links"`
	ExternalDomains []string `json:"external_domains"`
	ExternalLinks   []Link   `json:"external_links"`
	ElapsedMs       int64    `json:"elapsed_ms"`
}

var emailRe = regexp.MustCompile(`[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}`)

func headerGet(r *colly.Response, key string) string {
	if r == nil || r.Headers == nil {
		return ""
	}
	return r.Headers.Get(key)
}

func collapse(s string) string {
	return strings.Join(strings.Fields(s), " ")
}

func firstRunes(s string, n int) string {
	r := []rune(s)
	if len(r) <= n {
		return s
	}
	return string(r[:n])
}

func boolOr(p *bool, def bool) bool {
	if p == nil {
		return def
	}
	return *p
}

func hostOf(raw string) string {
	u, err := url.Parse(raw)
	if err != nil {
		return ""
	}
	return strings.ToLower(u.Hostname())
}

func originOf(raw string) string {
	u, err := url.Parse(raw)
	if err != nil {
		return ""
	}
	if u.Scheme == "" {
		u.Scheme = "https"
	}
	return u.Scheme + "://" + u.Host
}

func normalizeURL(base, href string) string {
	href = strings.TrimSpace(href)
	if href == "" {
		return ""
	}
	low := strings.ToLower(href)
	if strings.HasPrefix(low, "javascript:") || strings.HasPrefix(low, "mailto:") || strings.HasPrefix(low, "tel:") || strings.HasPrefix(low, "data:") {
		return ""
	}
	u, err := url.Parse(href)
	if err != nil {
		return ""
	}
	if !u.IsAbs() {
		b, err2 := url.Parse(base)
		if err2 != nil {
			return ""
		}
		u = b.ResolveReference(u)
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return ""
	}
	u.Fragment = ""
	return u.String()
}

func buildCollector(o Options, maxDepth int) *colly.Collector {
	if o.TimeoutMs <= 0 {
		o.TimeoutMs = 15000
	}
	if o.Parallelism <= 0 {
		o.Parallelism = 4
	}
	if o.Parallelism > 8 {
		o.Parallelism = 8
	}
	ua := o.UserAgent
	if ua == "" {
		ua = "zColly-LF/0.1 (+https://github.com/PassByYou888/zColly-LF)"
	}
	c := colly.NewCollector(
		colly.Async(true),
		colly.MaxDepth(maxDepth+1),
		colly.UserAgent(ua),
		colly.MaxBodySize(6*1024*1024),
	)
	c.SetRequestTimeout(time.Duration(o.TimeoutMs) * time.Millisecond)
	limit := &colly.LimitRule{DomainGlob: "*", Parallelism: o.Parallelism}
	if o.DelayMs > 0 {
		limit.Delay = time.Duration(o.DelayMs) * time.Millisecond
	}
	_ = c.Limit(limit)
	return c
}

func matchFilters(raw string, o Options) bool {
	if o.IncludePattern != "" {
		re, err := regexp.Compile(o.IncludePattern)
		if err == nil && !re.MatchString(raw) {
			return false
		}
	}
	if o.ExcludePattern != "" {
		re, err := regexp.Compile(o.ExcludePattern)
		if err == nil && re.MatchString(raw) {
			return false
		}
	}
	return true
}

func extractDom(root *goquery.Selection, rules *ExtractRules, base string) ([]string, []ExtractRow) {
	cols := make([]string, 0, len(rules.Fields))
	for _, f := range rules.Fields {
		cols = append(cols, f.Name)
	}
	rows := make([]ExtractRow, 0)
	buildRow := func(scope *goquery.Selection) ExtractRow {
		row := ExtractRow{Fields: make([]ExtractField, 0, len(rules.Fields)), Map: map[string]string{}}
		for _, f := range rules.Fields {
			ef := ExtractField{Name: f.Name}
			sel := scope.Find(f.Selector)
			if f.Selector == "." || f.Selector == "" {
				sel = scope
			}
			if f.All {
				vals := make([]string, 0)
				sel.Each(func(_ int, s *goquery.Selection) {
					var v string
					if f.Attr != "" {
						v, _ = s.Attr(f.Attr)
					} else {
						v = s.Text()
					}
					v = collapse(v)
					if v != "" {
						vals = append(vals, v)
					}
				})
				ef.Values = vals
				ef.Value = strings.Join(vals, ", ")
			} else {
				node := sel.First()
				var v string
				if f.Attr != "" {
					v, _ = node.Attr(f.Attr)
				} else {
					v = node.Text()
				}
				ef.Value = collapse(v)
				if f.Attr == "href" || f.Attr == "src" {
					ef.Value = normalizeURL(base, ef.Value)
				}
			}
			row.Fields = append(row.Fields, ef)
			row.Map[f.Name] = ef.Value
		}
		return row
	}
	if rules.RowSelector != "" {
		root.Find(rules.RowSelector).Each(func(_ int, s *goquery.Selection) {
			rows = append(rows, buildRow(s))
		})
	} else {
		rows = append(rows, buildRow(root))
	}
	return cols, rows
}

func runFetch(o Options) any {
	started := time.Now()
	u := strings.TrimSpace(o.URL)
	if u == "" {
		return FetchResult{OK: false, Mode: "fetch", Error: "url is required"}
	}
	if _, err := url.ParseRequestURI(u); err != nil || hostOf(u) == "" {
		return FetchResult{OK: false, Mode: "fetch", URL: u, Error: "invalid url: " + u}
	}
	c := buildCollector(o, 0)
	res := FetchResult{Mode: "fetch", URL: u, FinalURL: u, Links: make([]Link, 0)}
	var mu sync.Mutex
	var firstErr string
	c.OnResponse(func(r *colly.Response) {
		mu.Lock()
		defer mu.Unlock()
		res.Status = r.StatusCode
		res.ContentType = headerGet(r, "Content-Type")
		res.FinalURL = r.Request.URL.String()
		res.HTMLLen = len(r.Body)
	})
	c.OnError(func(r *colly.Response, err error) {
		mu.Lock()
		defer mu.Unlock()
		if r != nil && r.StatusCode > 0 {
			res.Status = r.StatusCode
			res.FinalURL = r.Request.URL.String()
		}
		if firstErr == "" {
			firstErr = err.Error()
		}
	})
	c.OnHTML("html", func(e *colly.HTMLElement) {
		mu.Lock()
		defer mu.Unlock()
		res.Title = collapse(e.DOM.Find("title").First().Text())
		e.DOM.Find("meta[name=description]").EachWithBreak(func(_ int, s *goquery.Selection) bool {
			if v, ok := s.Attr("content"); ok {
				res.Description = collapse(v)
				return false
			}
			return true
		})
		res.Lang, _ = e.DOM.Find("html").First().Attr("lang")
		base := res.FinalURL
		if base == "" {
			base = u
		}
		seen := map[string]bool{}
		e.DOM.Find("a[href]").Each(func(_ int, s *goquery.Selection) {
			href, _ := s.Attr("href")
			abs := normalizeURL(base, href)
			if abs == "" || seen[abs] {
				return
			}
			seen[abs] = true
			res.Links = append(res.Links, Link{URL: abs, Text: collapse(s.Text()), Internal: hostOf(abs) == hostOf(base)})
		})
		res.LinksCount = len(res.Links)
		e.DOM.Find("script, style, noscript").Remove()
		text := collapse(e.DOM.Find("body").First().Text())
		res.TextLen = len([]rune(text))
		if len(text) > 120000 {
			text = string([]rune(text)[:120000])
		}
		res.Text = text
	})
	if err := c.Visit(u); err != nil {
		firstErr = err.Error()
	}
	c.Wait()
	res.ElapsedMs = time.Since(started).Milliseconds()
	if res.Status >= 200 && res.Status < 400 {
		res.OK = true
	} else {
		res.OK = false
		if firstErr != "" {
			res.Error = firstErr
		} else {
			res.Error = fmt.Sprintf("HTTP %d", res.Status)
		}
	}
	return res
}

type crawlData struct {
	Result CrawlResult
	Pages  []Page
	Links  []Link
}

func runCrawlCore(o Options, wantLinks bool) crawlData {
	started := time.Now()
	startURLs := make([]string, 0)
	if strings.TrimSpace(o.URL) != "" {
		startURLs = append(startURLs, strings.TrimSpace(o.URL))
	}
	for _, u := range o.StartURLs {
		if strings.TrimSpace(u) != "" {
			startURLs = append(startURLs, strings.TrimSpace(u))
		}
	}
	if len(startURLs) == 0 {
		for _, u := range o.URLs {
			if strings.TrimSpace(u) != "" {
				startURLs = append(startURLs, strings.TrimSpace(u))
			}
		}
	}
	out := crawlData{Result: CrawlResult{Mode: o.Mode, StartURLs: startURLs}}
	if len(startURLs) == 0 {
		out.Result.Error = "at least one start url is required"
		return out
	}
	maxDepth := o.MaxDepth
	if maxDepth < 0 {
		maxDepth = 0
	}
	if maxDepth > 4 {
		maxDepth = 4
	}
	maxPages := o.MaxPages
	if maxPages <= 0 {
		maxPages = 30
	}
	if maxPages > 300 {
		maxPages = 300
	}
	sameDomain := boolOr(o.SameDomain, true)
	allowedHosts := map[string]bool{}
	for _, u := range startURLs {
		if h := hostOf(u); h != "" {
			allowedHosts[h] = true
		}
	}
	for _, d := range o.AllowedDomains {
		h := strings.ToLower(strings.TrimSpace(d))
		if h != "" {
			allowedHosts[h] = true
		}
	}
	c := buildCollector(o, maxDepth)
	var mu sync.Mutex
	pages := make([]Page, 0)
	links := make([]Link, 0)
	linkSeen := map[string]bool{}
	statusByURL := map[string]int{}
	ctByURL := map[string]string{}
	errorByURL := map[string]string{}
	startByURL := map[string]int64{}
	c.OnRequest(func(r *colly.Request) {
		mu.Lock()
		startByURL[r.URL.String()] = time.Now().UnixNano()
		mu.Unlock()
	})
	c.OnResponse(func(r *colly.Response) {
		mu.Lock()
		statusByURL[r.Request.URL.String()] = r.StatusCode
		ctByURL[r.Request.URL.String()] = headerGet(r, "Content-Type")
		mu.Unlock()
	})
	c.OnError(func(r *colly.Response, err error) {
		mu.Lock()
		if r != nil && r.Request != nil {
			u := r.Request.URL.String()
			if r.StatusCode > 0 {
				statusByURL[u] = r.StatusCode
			}
			errorByURL[u] = err.Error()
			ctByURL[u] = headerGet(r, "Content-Type")
			// Record an error page once.
			dup := false
			for _, p := range pages {
				if p.URL == u {
					dup = true
					break
				}
			}
			if !dup {
				d := 0
				if r.Request.Depth > 0 {
					d = r.Request.Depth - 1
				}
				pages = append(pages, Page{URL: u, Depth: d, Status: r.StatusCode, ContentType: ctByURL[u], Error: err.Error(), ElapsedMs: time.Since(started).Milliseconds()})
			}
		}
		mu.Unlock()
	})
	c.OnHTML("html", func(e *colly.HTMLElement) {
		mu.Lock()
		defer mu.Unlock()
		if len(pages) >= maxPages {
			return
		}
		u := e.Request.URL.String()
		depth := 0
		if e.Request.Depth > 0 {
			depth = e.Request.Depth - 1
		}
		p := Page{
			URL:         u,
			Depth:       depth,
			Status:      statusByURL[u],
			ContentType: ctByURL[u],
			Title:       collapse(e.DOM.Find("title").First().Text()),
		}
		if p.Status == 0 {
			p.Status = 200
		}
		if st, ok := startByURL[u]; ok {
			p.ElapsedMs = (time.Now().UnixNano() - st) / 1000000
		}
		base := u
		pageLinks := 0
		e.DOM.Find("a[href]").Each(func(_ int, s *goquery.Selection) {
			href, _ := s.Attr("href")
			abs := normalizeURL(base, href)
			if abs == "" {
				return
			}
			pageLinks++
			internal := hostOf(abs) == hostOf(u)
			key := u + " -> " + abs
			if !linkSeen[key] {
				linkSeen[key] = true
				links = append(links, Link{Source: u, URL: abs, Text: collapse(s.Text()), Internal: internal})
			}
			if depth < maxDepth && len(pages) < maxPages && matchFilters(abs, o) {
				if sameDomain && internal {
					_ = e.Request.Visit(abs)
				} else if !sameDomain {
					_ = e.Request.Visit(abs)
				}
			}
		})
		p.LinksCount = pageLinks
		// Text excerpt (strip scripts/styles first).
		e.DOM.Find("script, style, noscript").Remove()
		text := collapse(e.DOM.Find("body").First().Text())
		p.TextLen = len([]rune(text))
		p.TextExcerpt = firstRunes(text, 220)
		pages = append(pages, p)
	})
	for _, u := range startURLs {
		_ = c.Visit(u)
	}
	c.Wait()

	sort.SliceStable(pages, func(i, j int) bool {
		if pages[i].Depth != pages[j].Depth {
			return pages[i].Depth < pages[j].Depth
		}
		if pages[i].URL == startURLs[0] {
			return true
		}
		if pages[j].URL == startURLs[0] {
			return false
		}
		return pages[i].URL < pages[j].URL
	})
	if len(pages) > maxPages {
		pages = pages[:maxPages]
	}
	sort.SliceStable(links, func(i, j int) bool {
		if links[i].Internal != links[j].Internal {
			return links[i].Internal
		}
		return links[i].URL < links[j].URL
	})
	internal, external := 0, 0
	maxSeen := 0
	okCount, errCount := 0, 0
	for _, p := range pages {
		if p.Depth > maxSeen {
			maxSeen = p.Depth
		}
		if p.Status >= 200 && p.Status < 400 && p.Error == "" {
			okCount++
		} else {
			errCount++
		}
	}
	for _, l := range links {
		if l.Internal {
			internal++
		} else {
			external++
		}
	}
	out.Pages = pages
	out.Links = links
	out.Result.OK = len(pages) > 0 && okCount > 0
	out.Result.Pages = pages
	out.Result.TotalPages = len(pages)
	out.Result.PagesOK = okCount
	out.Result.PagesError = errCount
	out.Result.TotalLinks = len(links)
	out.Result.InternalLinks = internal
	out.Result.ExternalLinks = external
	out.Result.MaxDepthSeen = maxSeen
	out.Result.ElapsedMs = time.Since(started).Milliseconds()
	if wantLinks {
		out.Result.Links = links
	}
	if !out.Result.OK && len(pages) == 0 {
		out.Result.Error = "no pages were fetched"
	}
	return out
}

func runCrawl(o Options) any {
	o.Mode = "crawl"
	return runCrawlCore(o, false).Result
}

func runLinks(o Options) any {
	o.Mode = "links"
	d := runCrawlCore(o, true)
	return d.Result
}

func runExtract(o Options) any {
	started := time.Now()
	res := ExtractResult{Mode: "extract", URL: o.URL, FinalURL: o.URL}
	if strings.TrimSpace(o.URL) == "" {
		res.Error = "url is required"
		return res
	}
	if o.Rules == nil || len(o.Rules.Fields) == 0 {
		res.Error = "rules.fields is required"
		return res
	}
	c := buildCollector(o, 0)
	var mu sync.Mutex
	var firstErr string
	c.OnResponse(func(r *colly.Response) {
		mu.Lock()
		res.Status = r.StatusCode
		res.FinalURL = r.Request.URL.String()
		mu.Unlock()
	})
	c.OnError(func(r *colly.Response, err error) {
		mu.Lock()
		if r != nil && r.StatusCode > 0 {
			res.Status = r.StatusCode
		}
		if firstErr == "" {
			firstErr = err.Error()
		}
		mu.Unlock()
	})
	c.OnHTML("html", func(e *colly.HTMLElement) {
		mu.Lock()
		defer mu.Unlock()
		res.Title = collapse(e.DOM.Find("title").First().Text())
		cols, rows := extractDom(e.DOM, o.Rules, res.FinalURL)
		res.Columns = cols
		res.Rows = rows
		res.RowCount = len(rows)
	})
	if err := c.Visit(o.URL); err != nil {
		firstErr = err.Error()
	}
	c.Wait()
	res.ElapsedMs = time.Since(started).Milliseconds()
	res.OK = res.Status >= 200 && res.Status < 400 && res.Error == "" && res.Status != 0
	if !res.OK {
		if firstErr != "" {
			res.Error = firstErr
		} else if res.Status == 0 {
			res.Error = "no response"
		} else {
			res.Error = fmt.Sprintf("HTTP %d", res.Status)
		}
	}
	return res
}

func auditOne(raw string, o Options) AuditItem {
	started := time.Now()
	item := AuditItem{URL: raw}
	if hostOf(raw) == "" {
		item.Error = "invalid url"
		return item
	}
	c := buildCollector(o, 0)
	var mu sync.Mutex
	var firstErr string
	c.OnResponse(func(r *colly.Response) {
		mu.Lock()
		item.Status = r.StatusCode
		item.ContentType = headerGet(r, "Content-Type")
		item.Bytes = len(r.Body)
		item.FinalURL = r.Request.URL.String()
		mu.Unlock()
	})
	c.OnError(func(r *colly.Response, err error) {
		mu.Lock()
		if r != nil && r.StatusCode > 0 {
			item.Status = r.StatusCode
			item.ContentType = headerGet(r, "Content-Type")
			item.FinalURL = r.Request.URL.String()
		}
		if firstErr == "" {
			firstErr = err.Error()
		}
		mu.Unlock()
	})
	c.OnHTML("html", func(e *colly.HTMLElement) {
		mu.Lock()
		defer mu.Unlock()
		item.Title = collapse(e.DOM.Find("title").First().Text())
		e.DOM.Find("meta[name=description]").EachWithBreak(func(_ int, s *goquery.Selection) bool {
			if v, ok := s.Attr("content"); ok {
				item.MetaDescription = collapse(v)
				return false
			}
			return true
		})
		item.Canonical, _ = e.DOM.Find("link[rel=canonical]").First().Attr("href")
		item.OGTitle, _ = e.DOM.Find("meta[property='og:title']").First().Attr("content")
		item.OGImage, _ = e.DOM.Find("meta[property='og:image']").First().Attr("content")
		item.Lang, _ = e.DOM.Find("html").First().Attr("lang")
		e.DOM.Find("h1").Each(func(_ int, s *goquery.Selection) {
			item.H1Count++
			item.H1s = append(item.H1s, collapse(s.Text()))
		})
		base := item.FinalURL
		if base == "" {
			base = raw
		}
		e.DOM.Find("img").Each(func(_ int, s *goquery.Selection) {
			item.ImgCount++
			alt, ok := s.Attr("alt")
			if !ok || strings.TrimSpace(alt) == "" {
				item.ImgMissingAlt++
			}
		})
		e.DOM.Find("a[href]").Each(func(_ int, s *goquery.Selection) {
			href, _ := s.Attr("href")
			abs := normalizeURL(base, href)
			if abs == "" {
				return
			}
			item.LinkCount++
			if hostOf(abs) == hostOf(base) {
				item.InternalLinks++
			} else {
				item.ExternalLinks++
			}
		})
		e.DOM.Find("script, style, noscript").Remove()
		text := collapse(e.DOM.Find("body").First().Text())
		item.WordCount = len(strings.Fields(text))
	})
	if err := c.Visit(raw); err != nil && firstErr == "" {
		firstErr = err.Error()
	}
	c.Wait()
	item.ElapsedMs = time.Since(started).Milliseconds()
	item.OK = item.Status >= 200 && item.Status < 400 && firstErr == ""
	if !item.OK {
		if firstErr != "" {
			item.Error = firstErr
		} else if item.Status == 0 {
			item.Error = "no response"
		} else {
			item.Error = fmt.Sprintf("HTTP %d", item.Status)
		}
	}
	return item
}

func runAudit(o Options) any {
	started := time.Now()
	urls := make([]string, 0)
	if strings.TrimSpace(o.URL) != "" {
		urls = append(urls, strings.TrimSpace(o.URL))
	}
	for _, u := range o.URLs {
		if strings.TrimSpace(u) != "" {
			urls = append(urls, strings.TrimSpace(u))
		}
	}
	res := AuditResult{Mode: "audit", Items: make([]AuditItem, 0)}
	if len(urls) == 0 {
		res.ElapsedMs = time.Since(started).Milliseconds()
		return res
	}
	if len(urls) > 20 {
		urls = urls[:20]
	}
	for _, u := range urls {
		item := auditOne(u, o)
		res.Items = append(res.Items, item)
		if item.OK {
			res.OKCount++
		} else {
			res.ErrCount++
		}
	}
	res.Count = len(res.Items)
	res.OK = res.Count > 0 && res.OKCount > 0
	res.ElapsedMs = time.Since(started).Milliseconds()
	return res
}

type robotsGroup struct {
	agents  []string
	allows  []string
	disallows []string
}

func parseRobots(body string) ([]RobotsRule, []string) {
	rules := make([]RobotsRule, 0)
	sitemaps := make([]string, 0)
	groups := make([]*robotsGroup, 0)
	var current *robotsGroup
	lastWasAgent := false
	for _, rawLine := range strings.Split(body, "\n") {
		line := rawLine
		if i := strings.Index(line, "#"); i >= 0 {
			line = line[:i]
		}
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		ci := strings.Index(line, ":")
		if ci < 0 {
			continue
		}
		key := strings.ToLower(strings.TrimSpace(line[:ci]))
		val := strings.TrimSpace(line[ci+1:])
		switch key {
		case "user-agent":
			if current == nil || !lastWasAgent {
				current = &robotsGroup{}
				groups = append(groups, current)
			}
			current.agents = append(current.agents, strings.ToLower(val))
			lastWasAgent = true
		case "allow":
			if current != nil {
				current.allows = append(current.allows, val)
			}
			lastWasAgent = false
		case "disallow":
			if current != nil {
				current.disallows = append(current.disallows, val)
			}
			lastWasAgent = false
		case "sitemap":
			if val != "" {
				sitemaps = append(sitemaps, val)
			}
			lastWasAgent = false
		default:
			lastWasAgent = false
		}
	}
	// Prefer specific agent "zcolly-lf" groups; fall back to "*".
	for _, g := range groups {
		specific := false
		star := false
		for _, a := range g.agents {
			if a == "zcolly-lf" || strings.Contains(a, "colly") {
				specific = true
			}
			if a == "*" {
				star = true
			}
		}
		if specific || star {
			agent := "*"
			if specific {
				agent = "zColly-LF"
			}
			for _, d := range g.disallows {
				if d != "" {
					rules = append(rules, RobotsRule{Agent: agent, Allow: false, Path: d})
				}
			}
			for _, a := range g.allows {
				if a != "" {
					rules = append(rules, RobotsRule{Agent: agent, Allow: true, Path: a})
				}
			}
		}
	}
	return rules, sitemaps
}

func checkRobots(rules []RobotsRule, target string) (bool, string) {
	u, err := url.Parse(target)
	if err != nil {
		return true, ""
	}
	path := u.EscapedPath()
	if path == "" {
		path = "/"
	}
	if u.RawQuery != "" {
		path += "?" + u.RawQuery
	}
	bestLen := -1
	allowed := true
	bestRule := ""
	for _, r := range rules {
		p := r.Path
		if p == "" {
			continue
		}
		matched := false
		if strings.HasSuffix(p, "$") {
			matched = strings.HasSuffix(path, strings.TrimSuffix(p, "$"))
		} else if strings.Contains(p, "*") {
			parts := strings.Split(p, "*")
			idx := 0
			ok := true
			for _, part := range parts {
				if part == "" {
					continue
				}
				j := strings.Index(path[idx:], part)
				if j < 0 {
					ok = false
					break
				}
				idx += j + len(part)
			}
			matched = ok
		} else {
			matched = strings.HasPrefix(path, p)
		}
		if matched {
			if len(p) > bestLen {
				bestLen = len(p)
				allowed = r.Allow
				if r.Allow {
					bestRule = "Allow: " + p
				} else {
					bestRule = "Disallow: " + p
				}
			} else if len(p) == bestLen && r.Allow {
				allowed = true
				bestRule = "Allow: " + p
			}
		}
	}
	if bestLen < 0 {
		bestRule = "no matching rule (allowed)"
	}
	return allowed, bestRule
}

func runRobots(o Options) any {
	started := time.Now()
	res := RobotsResult{Mode: "robots", URL: o.URL, Rules: make([]RobotsRule, 0), Sitemaps: make([]string, 0), Checked: make([]RobotsCheck, 0)}
	if strings.TrimSpace(o.URL) == "" {
		return res
	}
	base := originOf(o.URL)
	if base == "" {
		return res
	}
	robotsURL := base + "/robots.txt"
	res.RobotsURL = robotsURL
	c := buildCollector(o, 0)
	var mu sync.Mutex
	var body strings.Builder
	c.OnResponse(func(r *colly.Response) {
		mu.Lock()
		res.Status = r.StatusCode
		if r.StatusCode >= 200 && r.StatusCode < 300 {
			res.Found = true
			body.Write(r.Body)
		}
		mu.Unlock()
	})
	c.OnError(func(r *colly.Response, err error) {
		mu.Lock()
		if r != nil && r.StatusCode > 0 {
			res.Status = r.StatusCode
		}
		mu.Unlock()
	})
	_ = c.Visit(robotsURL)
	c.Wait()
	if res.Found {
		res.Content = body.String()
		if len(res.Content) > 100000 {
			res.Content = res.Content[:100000]
		}
		res.Rules, res.Sitemaps = parseRobots(res.Content)
	} else if res.Status == 0 {
		res.Status = 404
	}
	testURLs := make([]string, 0)
	testURLs = append(testURLs, o.URL)
	testURLs = append(testURLs, o.URLsToTest...)
	seen := map[string]bool{}
	for _, t := range testURLs {
		if t == "" || seen[t] {
			continue
		}
		seen[t] = true
		if res.Found {
			allow, rule := checkRobots(res.Rules, t)
			res.Checked = append(res.Checked, RobotsCheck{URL: t, Allowed: allow, Rule: rule})
		} else {
			res.Checked = append(res.Checked, RobotsCheck{URL: t, Allowed: true, Rule: "robots.txt missing (allowed)"})
		}
	}
	res.OK = true
	res.ElapsedMs = time.Since(started).Milliseconds()
	return res
}

func xmlEscape(s string) string {
	r := strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", "\"", "&quot;", "'", "&apos;")
	return r.Replace(s)
}

func runSitemap(o Options) any {
	started := time.Now()
	o.Mode = "sitemap"
	d := runCrawlCore(o, false)
	res := SitemapResult{Mode: "sitemap", XML: "", URLs: make([]string, 0), Pages: d.Pages, TotalPages: len(d.Pages)}
	seen := map[string]bool{}
	for _, p := range d.Pages {
		if p.Error != "" || p.Status < 200 || p.Status >= 400 || seen[p.URL] {
			continue
		}
		seen[p.URL] = true
		res.URLs = append(res.URLs, p.URL)
	}
	var b strings.Builder
	b.WriteString("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
	b.WriteString("<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n")
	for _, u := range res.URLs {
		b.WriteString("  <url><loc>" + xmlEscape(u) + "</loc></url>\n")
	}
	b.WriteString("</urlset>\n")
	res.XML = b.String()
	res.URLCount = len(res.URLs)
	res.OK = res.URLCount > 0
	res.ElapsedMs = time.Since(started).Milliseconds()
	return res
}

func runContacts(o Options) any {
	started := time.Now()
	o.Mode = "contacts"
	d := runCrawlCore(o, true)
	res := ContactResult{Mode: "contacts", StartURLs: d.Result.StartURLs, PagesScanned: len(d.Pages),
		Emails: make([]string, 0), Assets: make([]Link, 0), SocialLinks: make([]Link, 0),
		ExternalDomains: make([]string, 0), ExternalLinks: make([]Link, 0)}
	emails := map[string]bool{}
	extDomains := map[string]bool{}
	assetExts := []string{".pdf", ".zip", ".doc", ".docx", ".xls", ".xlsx", ".csv", ".ppt", ".pptx", ".apk", ".exe", ".dmg", ".tar.gz"}
	socialHosts := []string{"github.com", "twitter.com", "x.com", "linkedin.com", "facebook.com", "youtube.com", "weibo.com", "bilibili.com", "instagram.com", "t.me", "discord.gg"}
	socialSeen := map[string]bool{}
	assetSeen := map[string]bool{}
	extLinkSeen := map[string]bool{}
	for _, l := range d.Links {
		low := strings.ToLower(l.URL)
		if strings.HasPrefix(low, "mailto:") {
			continue
		}
		if l.Internal {
			if i := strings.Index(l.URL, "?"); i >= 0 {
				// still inspect emails in text below
			}
			for _, m := range emailRe.FindAllString(l.Text, -1) {
				emails[strings.ToLower(m)] = true
			}
			for _, ext := range assetExts {
				if strings.HasSuffix(low, ext) && !assetSeen[l.URL] {
					assetSeen[l.URL] = true
					res.Assets = append(res.Assets, l)
				}
			}
			continue
		}
		h := hostOf(l.URL)
		if h != "" && !extDomains[h] {
			extDomains[h] = true
			res.ExternalDomains = append(res.ExternalDomains, h)
		}
		isSocial := false
		for _, sh := range socialHosts {
			if h == sh || strings.HasSuffix(h, "."+sh) {
				isSocial = true
				break
			}
		}
		if isSocial && !socialSeen[l.URL] {
			socialSeen[l.URL] = true
			res.SocialLinks = append(res.SocialLinks, l)
		} else if !isSocial && !extLinkSeen[l.URL] && len(res.ExternalLinks) < 50 {
			extLinkSeen[l.URL] = true
			res.ExternalLinks = append(res.ExternalLinks, l)
		}
	}
	// Emails can also appear in raw page excerpts or query data; scan crawled page titles/excerpts too.
	for _, p := range d.Pages {
		for _, m := range emailRe.FindAllString(p.TextExcerpt, -1) {
			emails[strings.ToLower(m)] = true
		}
	}
	for e := range emails {
		res.Emails = append(res.Emails, e)
	}
	sort.Strings(res.Emails)
	sort.Strings(res.ExternalDomains)
	if res.Assets == nil {
		res.Assets = make([]Link, 0)
	}
	if res.SocialLinks == nil {
		res.SocialLinks = make([]Link, 0)
	}
	if res.ExternalLinks == nil {
		res.ExternalLinks = make([]Link, 0)
	}
	res.OK = len(d.Pages) > 0
	res.ElapsedMs = time.Since(started).Milliseconds()
	return res
}

func main() {
	raw, err := io.ReadAll(os.Stdin)
	if err != nil {
		b, _ := json.Marshal(map[string]any{"ok": false, "error": "read stdin failed: " + err.Error()})
		fmt.Println(string(b))
		return
	}
	var o Options
	if err := json.Unmarshal(raw, &o); err != nil {
		b, _ := json.Marshal(map[string]any{"ok": false, "error": "invalid request json: " + err.Error()})
		fmt.Println(string(b))
		return
	}
	var result any
	switch o.Mode {
	case "fetch":
		result = runFetch(o)
	case "crawl":
		result = runCrawl(o)
	case "links":
		result = runLinks(o)
	case "extract":
		result = runExtract(o)
	case "audit":
		result = runAudit(o)
	case "robots":
		result = runRobots(o)
	case "sitemap":
		result = runSitemap(o)
	case "contacts":
		result = runContacts(o)
	default:
		result = map[string]any{"ok": false, "error": "unknown mode: " + o.Mode}
	}
	enc := json.NewEncoder(os.Stdout)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(result); err != nil {
		fmt.Fprintln(os.Stderr, "encode failed:", err)
	}
}