#!/data/data/com.termux/files/usr/bin/bash
# AUVYK server di Termux + link publik gratis (Cloudflare quick tunnel)
cd "$(dirname "$0")"
[ -d node_modules ] || npm install --omit=dev
[ -f .secret ] || head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > .secret
export JWT_SECRET="$(cat .secret)"
termux-wake-lock 2>/dev/null
node server.js &
sleep 3
echo ""
echo ">>> Cari link https://xxxx.trycloudflare.com di bawah, itu alamat servernya <<<"
cloudflared tunnel --url http://localhost:3000
