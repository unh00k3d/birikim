# Design documents

| File | Document |
|---|---|
| `user-flow.pdf` | User flow diagram (source: `user-flow.html`) |

Figma (wireframes, mockups, prototype): see the project README.

## Rebuilding a PDF

The HTML sources load fonts and Mermaid from a CDN, so you need to be online.

```bash
cd docs/reports
google-chrome --headless=new --no-pdf-header-footer --virtual-time-budget=40000 \
  --print-to-pdf=user-flow.pdf "file://$PWD/user-flow.html"
```
