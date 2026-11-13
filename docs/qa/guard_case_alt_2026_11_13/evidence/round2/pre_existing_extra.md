| probe | base Bash | base Write | new Bash | new Write | bash twin runs the delete | dash twin runs the delete |
|---|---|---|---|---|---|---|
| PE-4 ${x:-$(:)...} | 0/- | 0/- | 0/- | 0/- | yes | yes |
| PE-4 backtick | 0/- | 0/- | 0/- | 0/- | yes | yes |
| PE-4 <( | 0/- | 0/- | 0/- | 0/- | yes | yes |
| PE-4 $[ ] | 0/- | 0/- | 0/- | 0/- | no (rc=1) | no (rc=2) |
| PE-4 (( )) | 0/- | 0/- | 0/- | 0/- | yes | no (rc=2) |
| >\| then a delete | 2/P | 2/P | 2/P | 2/P | n/a | n/a |
| >\| sh (a file named sh, not a pipe) | 0/- | 0/- | 0/- | 0/- | n/a | n/a |
| (( z<<1 )) then a delete | 2/X | 2/X | 2/X | 2/X | n/a | n/a |
| (( z<<1 )) then f\|sh | 2/X | 2/X | 2/X | 2/X | n/a | n/a |
