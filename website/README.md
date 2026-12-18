# Website

Company and marketing site for `swoopdry.in`. Plain static HTML, CSS and a little JS: no build step, no framework, no external requests (fonts are self-hosted).

The web booking site for iOS users (`book.swoopdry.in`) is separate and not built yet.

## Pages

| URL | File | What |
|---|---|---|
| `/` | `public/index.html` | Home: how it works, Express vs Standard, per-piece prices, garment safety, areas, partner with us, app download, FAQ, contact |
| `/privacy` | `public/privacy.html` | Privacy policy (Play Store requirement) |
| `/terms` | `public/terms.html` | Terms of service |
| `/refunds` | `public/refunds.html` | Cancellation and refund policy (needed by Razorpay) |
| `/delete-account` | `public/delete-account.html` | Account deletion steps (Play Store "delete account URL") |
| any other | `public/404.html` | Not found |

nginx serves clean URLs: `/privacy` serves `privacy.html`, and `/privacy.html` redirects to `/privacy`.

Brand: Manrope, palette from the app (`app/lib/theme/colors.dart`), logo from `app/assets/brand/logo.png` (`public/assets/img/`).

## Edit

- Text lives directly in the HTML files. The header and footer are repeated in every page, so change them in all 6 files.
- Contact details used everywhere: WhatsApp `+91 98246 00531`, email `hello@swoopdry.in`, Instagram `@swoopdry`. Search and replace to change them.
- **Play Store link:** search for `PLAY_STORE_URL` in `index.html` (2 places). When the listing is live, set the `href` to `https://play.google.com/store/apps/details?id=in.swoopdry.app` and change "Coming soon on" to "Get it on".
- Prices, areas and the Express fee wording are on the home page; keep them in line with the backend settings.

## Preview locally

```bash
cd website/public
npx serve .          # clean URLs like /privacy work
# or: python3 -m http.server 8000   (then open /privacy.html instead of /privacy)
```

## Deploy (Contabo VPS, same server as the API)

1. DNS at GoDaddy: add A records `@` and `www` pointing to the VPS IP (`94.136.187.14`).
2. On the VPS as root:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/DevamGandhi294/SwoopDry/main/website/deploy/deploy-website.sh | bash
   ```

   After the first run you can also use `bash /opt/swoopdry-website/website/deploy/deploy-website.sh`.

The script pulls `main` into its own clone at `/opt/swoopdry-website` (separate from the API's `/opt/swoopdry`, so it never switches the API's branch), copies `website/public/` to `/var/www/swoopdry.in`, installs the nginx site from `deploy/nginx/swoopdry.in.conf` on the first run, and gets a Let's Encrypt certificate once DNS points at the server. Run the same command again for every update.

If `www` DNS was added after the first certificate: `certbot --nginx -d swoopdry.in -d www.swoopdry.in --expand`.
