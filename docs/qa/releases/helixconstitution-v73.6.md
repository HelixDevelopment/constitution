# Release helixconstitution-v73.6

- project: `constitution`
- class: `prerelease`
- released: 2026-12-04T12:20:27Z
- commit: `553e82cc480317dc136dbe02eb6bcef01e5a8f24`

## Platforms

| target | result | detail |
|---|---|---|
| github:HelixDevelopment/constitution | FAIL | HTTP 422: {  "message": "Validation Failed",  "errors": [    {      "resource": "Release",      "code": "custom",      "field": "body",      "message": "body is to |
| github:vasic-digital/HelixConstitution | FAIL | HTTP 307: {  "message": "Moved Permanently",  "url": "https://api.github.com/repositories/1250168567/releases",  "documentation_url": "https://docs.github.com/rest/gui |
| gitlab:helixdevelopment1/helixconstitution | PASS | (HTTP 201) |
| gitlab:vasic-digital/HelixConstitution | PASS | (HTTP 201) |
| codeberg | PASS | (HTTP 201) |
| m3w | PASS | (HTTP 201) |
| gitflic:helixdevelopment/helixconstitution | FAIL | HTTP 422: {"type":"org.springframework.http.converter.HttpMessageNotReadableException.type","title":"org.springframework.http.converter.HttpMessageNotReadableException.ti |
| gitverse:helixdevelopment/HelixConstitution | SKIP | already exists (HTTP 422) |

## Next candidate

`n/a` (not opened: --publish-only)
