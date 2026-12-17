# Long heading id repro

Short headings keep a closed id quote. Long headings (around 530+ characters of title text) truncate the slug and drop the closing quote, so later headings can be swallowed into the attribute.

## Control: short heading inside a list

- #### Short list heading stays intact

## Bug: long heading inside a list

- #### The media does influence our thinking. I remember in 2008 after QE was announced the market started moving after 6 months. During these 6 months, it seems 'they' were buying and 'we' were selling. The 'they' is the so-called operators, insiders, smart money etc. The 'we' is you and me. All the while, the media went hammer and tongs about how an average of 50 American banks were failing per month, week or day. Then one fine day in May 2009, when the left parties were voted out, Rakesh Jhunjhunwala (who I think is India's answer to Warren Buffet) made the immortal comment that 'the left is out and everyone is left out'. The rest is history. Now it looks like 'they' are buying and 'we' will be left out. A buy in commodities is the 'mother of all contrarian trades' at this juncture.

## Next chapter must survive

This h2 must remain a separate heading with its own closed id attribute. Before the fix, Apex emitted:

```html
<h4 id="the-media-does-influence-...-indias-answ>The media does influence...
```

with no closing quote before `>`, so `#next-chapter-must-survive` never became a real heading.

## Also fails outside a list

#### The media does influence our thinking. I remember in 2008 after QE was announced the market started moving after 6 months. During these 6 months, it seems 'they' were buying and 'we' were selling. The 'they' is the so-called operators, insiders, smart money etc. The 'we' is you and me. All the while, the media went hammer and tongs about how an average of 50 American banks were failing per month, week or day. Then one fine day in May 2009, when the left parties were voted out, Rakesh Jhunjhunwala (who I think is India's answer to Warren Buffet) made the immortal comment that 'the left is out and everyone is left out'. The rest is history. Now it looks like 'they' are buying and 'we' will be left out. A buy in commodities is the 'mother of all contrarian trades' at this juncture.

## Final marker

If this heading is present as `<h2 id="final-marker">`, the long heading above closed its id correctly.
