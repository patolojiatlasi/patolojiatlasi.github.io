# Source-driven HTML metadata for both editions. No network or publishing actions.
config <- yaml::read_yaml("_quarto.yml")
edition <- toupper(config$lang)
if (!edition %in% c("TR", "EN")) stop("Unknown atlas edition")
output <- config$project[["output-dir"]]
seo <- yaml::read_yaml("config/seo.yml")
editions <- lapply(c("TR", "EN"), function(code) {
  settings <- yaml::read_yaml(paste0("_quarto_", code, ".yml"))
  list(root = settings$book[["site-url"]],
       book = yaml::read_yaml(paste0("_quarto_chapters_", code, ".yml"))$book)
})
names(editions) <- c("TR", "EN")
chapter_paths <- function(book) {
  values <- unlist(book[c("chapters", "appendices")], use.names = FALSE)
  unique(sub("\\.qmd$", ".html", values[grepl("\\.qmd$", values)]))
}
paths <- lapply(editions, function(value) chapter_paths(value$book))
page_url <- function(code, path) {
  path <- sub("(^|/)index\\.html$", "\\1", path)
  paste0(editions[[code]]$root, path)
}
mapping <- yaml::read_yaml("chapter-mappings.yml")$chapters
pairs <- lapply(mapping, function(row) {
  # The English build prepares index_EN.qmd, but its configured homepage is index.qmd.
  en <- if (row$tr == "index" && row$en == "index_EN") "index" else row$en
  c(TR = paste0(row$tr, ".html"), EN = paste0(en, ".html"))
})
pairs <- Filter(function(pair) {
  pair[["TR"]] %in% paths$TR && pair[["EN"]] %in% paths$EN &&
    !any(pair %in% seo[["hreflang-exclude"]])
}, pairs)
alternates <- function(path) {
  match <- Filter(function(pair) identical(unname(pair[[edition]]), path), pairs)
  if (!length(match)) return(character())
  pair <- match[[1]]
  c(tr = page_url("TR", pair[["TR"]]), en = page_url("EN", pair[["EN"]]))
}
set_meta <- function(head, attribute, key, value) {
  nodes <- xml2::xml_find_all(head, paste0("meta[@", attribute, "='", key, "']"))
  xml2::xml_remove(nodes)
  node <- xml2::xml_add_child(head, "meta", content = value)
  xml2::xml_set_attr(node, attribute, key)
}

# schema.org JSON-LD (static facts only; no case data, no personal contact details).
author_person <- list(
  "@type" = "Person",
  name = "Serdar Balcı",
  url = "https://www.serdarbalci.com",
  identifier = "https://orcid.org/0000-0002-7852-3851",
  sameAs = list("https://orcid.org/0000-0002-7852-3851"),
  jobTitle = if (edition == "TR") "Patolog" else "Pathologist"
)
publisher_org <- list(
  "@type" = "Organization",
  name = if (edition == "TR") "Patoloji Atlası" else "Histopathology Atlas",
  url = editions[[edition]]$root,
  logo = paste0(editions[[edition]]$root, "images/", if (edition == "TR") "coverTR.png" else "coverEN.png"),
  sameAs = list("https://github.com/patolojiatlasi", "https://www.patolojinotlari.com/")
)
jsonld_for <- function(path, head, alt_links) {
  root <- editions[[edition]]$root
  lang <- tolower(edition)
  title <- xml2::xml_text(xml2::xml_find_first(head, "title"))
  desc_node <- xml2::xml_find_first(head, "meta[@name='description']")
  desc <- if (inherits(desc_node, "xml_missing")) NULL else xml2::xml_attr(desc_node, "content")
  site <- list("@type" = "WebSite", "@id" = paste0(root, "#website"), url = root,
               name = config$book$title, inLanguage = lang, description = config$book$description,
               publisher = publisher_org, author = author_person)
  if (path == "index.html") {
    book <- list(
      "@type" = c("Book", "LearningResource"), "@id" = paste0(root, "#atlas"), url = root,
      name = config$book$title, inLanguage = lang, description = config$book$description,
      image = paste0(root, config$book[["cover-image"]]), author = author_person,
      publisher = publisher_org, isAccessibleForFree = TRUE,
      learningResourceType = "Atlas", educationalLevel = "Higher education",
      audience = list("@type" = "EducationalAudience",
                      educationalRole = c("student", "teacher", "pathologist")),
      about = list("@type" = "MedicalSpecialty", name = "Pathology"),
      identifier = "https://doi.org/10.17605/OSF.IO/6W5K8",
      license = "https://creativecommons.org/licenses/by/4.0/"
    )
    if (length(alt_links)) {
      other <- setdiff(names(alt_links), lang)
      if (length(other)) site$sameAs <- unname(as.list(alt_links[other]))
    }
    graph <- list(site, book)
  } else {
    page <- list("@type" = "WebPage", url = page_url(edition, path), name = title,
                 inLanguage = lang, isPartOf = list("@id" = paste0(root, "#website")),
                 author = author_person)
    if (!is.null(desc)) page$description <- desc
    graph <- list(page)
  }
  jsonlite::toJSON(list("@context" = "https://schema.org", "@graph" = graph),
                   auto_unbox = TRUE, pretty = FALSE)
}
for (path in paths[[edition]]) {
  file <- file.path(output, path)
  if (!file.exists(file)) next # A focused render need not create every chapter.
  html <- xml2::read_html(file)
  head <- xml2::xml_find_first(html, "//head")
  # Replace Quarto's native canonical (if present), never add a duplicate.
  xml2::xml_remove(xml2::xml_find_all(head, "link[@rel='canonical']"))
  xml2::xml_add_child(head, "link", rel = "canonical", href = page_url(edition, path))
  xml2::xml_remove(xml2::xml_find_all(head, "link[@rel='alternate'][@hreflang]"))
  links <- alternates(path)
  for (code in names(links)) {
    xml2::xml_add_child(head, "link", rel = "alternate", hreflang = code, href = links[[code]])
  }
  description <- seo$descriptions[[edition]][[path]]
  if (!is.null(description)) {
    set_meta(head, "name", "description", description)
    set_meta(head, "property", "og:description", description)
    set_meta(head, "name", "twitter:description", description)
  }
  if (path == "index.html") {
    cover <- config$book[["cover-image"]]
    if (!file.exists(cover)) stop("Configured cover image is missing")
    cover_url <- paste0(editions[[edition]]$root, cover)
    set_meta(head, "property", "og:image", cover_url)
    set_meta(head, "name", "twitter:image", cover_url)
  }
  # Quarto percent-encodes leading '@' in twitter:creator / twitter:site handles.
  for (tw_key in c("twitter:creator", "twitter:site")) {
    tw_nodes <- xml2::xml_find_all(head, paste0("meta[@name='", tw_key, "']"))
    for (tw_node in tw_nodes) {
      tw_val <- xml2::xml_attr(tw_node, "content")
      if (!is.na(tw_val) && grepl("^%40", tw_val)) {
        xml2::xml_set_attr(tw_node, "content", sub("^%40", "@", tw_val))
      }
    }
  }
  xml2::xml_remove(xml2::xml_find_all(head, "script[@type='application/ld+json']"))
  ld <- xml2::xml_add_child(head, "script", as.character(jsonld_for(path, head, links)))
  xml2::xml_set_attr(ld, "type", "application/ld+json")
  xml2::write_html(html, file)
}
sitemap_file <- file.path(output, "sitemap.xml")
if (file.exists(sitemap_file)) {
  sitemap <- xml2::read_xml(sitemap_file)
  for (entry in xml2::xml_find_all(sitemap, "//*[local-name()='url']")) {
    loc <- xml2::xml_find_first(entry, "*[local-name()='loc']")
    path <- sub("^https?://[^/]+/", "", xml2::xml_text(loc))
    if (path == "") path <- "index.html"
    if (!path %in% paths[[edition]]) next
    xml2::xml_set_text(loc, page_url(edition, path))
    xml2::xml_remove(xml2::xml_find_all(entry, "*[local-name()='link'][@hreflang]"))
    links <- alternates(path)
    for (code in names(links)) {
      node <- xml2::read_xml(sprintf(
        '<xhtml:link xmlns:xhtml="http://www.w3.org/1999/xhtml" rel="alternate" hreflang="%s" href="%s"/>',
        code, links[[code]]))
      xml2::xml_add_child(entry, xml2::xml_root(node))
    }
  }
  xml2::write_xml(sitemap, sitemap_file)
}
robots_file <- file.path(output, "robots.txt")
if (file.exists(robots_file)) {
  robots <- readLines(robots_file, warn = FALSE)
  robots <- robots[!grepl("^Sitemap:", robots, ignore.case = TRUE)]
  writeLines(c(robots, paste0("Sitemap: ", editions[[edition]]$root, "sitemap.xml")), robots_file)
}
