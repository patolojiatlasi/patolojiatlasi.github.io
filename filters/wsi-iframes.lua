-- Adds loading="lazy" to every raw-HTML <iframe> so off-screen slide viewers
-- don't all start at once, gives whole-slide-viewer iframes that lack a title
-- an accessible name in the page language, defers tabbed WSI iframes by
-- rewriting src= to data-wsi-src= (for wsi-tabs.js), and adds lazy/async
-- decoding hints to images. Existing values are kept.
-- Self-check: filters/test-wsi-iframes.sh

local is_tr = false

local function fix_iframes(html, defer_wsi)
  return (html:gsub('<iframe(.-)>', function(attrs)
    if not attrs:find('loading=', 1, true) then
      attrs = ' loading="lazy"' .. attrs
    end
    -- Quarto's {{< video >}} shortcode emits title="" when none is given.
    attrs = attrs:gsub('title=""', 'title="Video"')
    if defer_wsi and not attrs:find('data-wsi-src=', 1, true) then
      attrs = attrs:gsub('(%s)src=(["\']https://images%.patolojiatlasi%.com/[^"\']+["\'])', '%1data-wsi-src=%2')
    end
    if not attrs:find('title=', 1, true) then
      local path = attrs:match('images%.patolojiatlasi%.com/([^"\']+)%.html')
      if path then
        local label = is_tr and 'Sanal mikroskop' or 'Whole-slide viewer'
        attrs = ' title="' .. label .. ' — ' .. path:gsub('/', ' / ') .. '"' .. attrs
      end
    end
    return '<iframe' .. attrs .. '>'
  end))
end

local function make_raw(defer_wsi)
  return function(el)
    if el.format == 'html' and el.text:find('<iframe', 1, true) then
      el.text = fix_iframes(el.text, defer_wsi)
      return el
    end
  end
end

local function fix_div(el)
  if el.classes:includes('panel-tabset') or el.classes:includes('tab-pane') then
    return el:walk({ RawBlock = make_raw(true), RawInline = make_raw(true) })
  end
end

local function fix_image(el)
  if not el.attributes.loading then
    el.attributes.loading = 'lazy'
  end
  if not el.attributes.decoding then
    el.attributes.decoding = 'async'
  end
  return el
end

return {
  { Meta = function(meta)
      is_tr = pandoc.utils.stringify(meta.lang or ''):lower():match('^tr') ~= nil
    end },
  { Div = fix_div },
  { RawBlock = make_raw(false), RawInline = make_raw(false), Image = fix_image },
}
