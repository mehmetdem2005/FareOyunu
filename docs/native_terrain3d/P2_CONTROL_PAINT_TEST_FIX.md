# Smoke test correction
46292667289 native builds pass; injected editor test parse failed due plan variable redeclaration. Prefix locals; restore original hole flag before height query (get_height may be undefined for holes). No runtime algorithm change. Preserve strict transaction gates.
