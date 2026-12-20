# Upload validation

What `data::asset::process::process_staged` refuses, per type. Every check runs in the blocking
pool on the staged file, with memory bounded whatever the file size.

## Size limit

- `Config.image_max_bytes` (default `DEFAULT_IMAGE_MAX_BYTES`, 50 MiB). Layering: CLI
  `--image-max-bytes` > env SHADOWCAT_IMAGE_MAX_BYTES > TOML > default.
- `process_staged` takes it as `max_image_bytes` and compares the staged size before `identify`
  reads anything (`refuse_over_image_limit`); the message names the limit. Callers pass
  `state.config.image_max_bytes`: `http::assets` upload, chunked completion, `mutate` replace and
  reconvert, `PostPublishDeps` / `FetchDeps` (chat images), `http::world_bundle` import.
- Separate from the per-role `upload_max_bytes` caps (every file type). Avatars keep their own
  128 KiB cap and run `check_decodable`, which also walks a JPEG with `identify::check_jpeg`.

## Arrived file, by type

- **Images under the decode bound:** decoded in full under `decode_limits`. A JPEG is first walked
  to its end-of-image marker (`identify::check_jpeg`), since the decoder fills a cut file with grey.
- **Images over `MAX_DECODE_ALLOC_BYTES`:** no pixel decode. `oversize::check` walks the
  structure: PNG chunks (every chunk CRC-32, `Walk::checksum` in `CHECKSUM_PIECE` pieces), GIF
  blocks and trailer, BMP rows (uncompressed length arithmetic; run-length codes walked), WebP
  RIFF size and chunks (`oversize::webp`), TIFF directory, entries, strips and tiles
  (`oversize::tiff`; a TIFF with no byte-count tag has each strip checked only for a start inside
  the file). Known gap: damage inside the compressed picture data of a WebP or a JPEG scan over the
  bound is not detected. The file is stored as it arrived, with no derivatives.
- **PDF** (`identify::check_pdf`): trailer (startxref and the end-of-file marker), `lopdf` load, at least one
  page, and every page's content streams decompressed (cap `MAX_PAGE_CONTENT_BYTES`) and parsed as
  operators to the end by `check_operations`, in steps of at most `MAX_PARSE_STEP_BYTES` (a single
  operation longer than that is refused as damaged). A step ends at a line break or, when none is in
  reach, after an operator and its white space (`operator_cuts`, which never cuts inside a comment,
  string, array, dictionary or inline image).
- **Video** (`identify::container`: `mp4_tracks`, `matroska_tracks`): every box or element
  header is walked, parts must fill the file and each parent exactly, no codec decode. A container
  holding audio only goes to the audio pipeline.
- **Audio** (`process::audio`): every packet is decoded; a damaged packet refuses the file. The
  decoded length is measured and a sound under a millisecond is refused (`LENGTH_UNREADABLE`).
  A FLAC is also checked for gaps: frame timestamps must be contiguous, and when the stream does not
  state its length the header size (`flac_header_len`) plus the frame bytes must equal the file
  size.
- **SVG** (`check_svg`) and **JSON** (`serde_json` read to the end) are parsed.

## Made files

After conversion the server reads back what it wrote before the row is committed:
`check_made_image` (canonical WebP, thumb, preview, grid sheet) and `check_made_sound` (Opus
siblings). A failure is `AssetError::Rejected(MADE_FILE_UNREADABLE)`.

## World import

`http::world_bundle::vet::vet_bundle_assets` runs `process_staged` on a scratch copy of every asset
file and sibling, with `image_max_bytes`. A passing asset takes the type, size and measured sound
length the bytes prove; a failing asset (or a sound with no length) is dropped and listed in
`ImportSummary.left_out`.

## Asset notices and browser

- `AssetOp::Measured` is the notice sent when a sound's loudness correction is stored; the version is
  unchanged.
- `AssetKind` and the browser's Kind filter have `pdf` and `video` besides image, audio and
  other. A pick opened with `presets.kind` of `pdf` or `video` locks to that kind: `AssetBrowser`'s
  `lockedKind` hides the Kind filter and re-applies the kind to every filter change.
