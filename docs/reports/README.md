# Design documents

| File | Document |
|---|---|
| `architecture-protocols.pdf` | Architecture and protocols, 3 pages (source: `architecture-protocols.html`) |
| `design-justification.pdf` | Design justification, 2 pages (source: `design-justification.html`) |
| `user-flow.pdf` | User flow diagram (source: `user-flow.html`) |

Figma (wireframes, mockups, prototype): see the project README.

## Rebuilding a PDF

The HTML sources load fonts and Mermaid from a CDN, so you need to be online.

```bash
cd docs/reports
google-chrome --headless=new --no-pdf-header-footer --virtual-time-budget=40000 \
  --print-to-pdf=user-flow.pdf "file://$PWD/user-flow.html"
google-chrome --headless=new --no-pdf-header-footer --allow-file-access-from-files \
  --virtual-time-budget=20000 --print-to-pdf=design-justification.pdf \
  "file://$PWD/design-justification.html"
google-chrome --headless=new --no-pdf-header-footer --virtual-time-budget=40000 \
  --print-to-pdf=architecture-protocols.pdf "file://$PWD/architecture-protocols.html"
```
