# Déploiement LUZOR Online Relay v1 sur un VPS 2 Go (RAM optimisée)

`server/luzor_relay.py` ne nécessite **aucune dépendance externe (`pip`)** et consomme **~15 Mo de RAM** au total, ce qui laisse toute la mémoire libre pour vos autres projets sur votre VPS 2 Go.

## 1. Lancement rapide sur le VPS (Linux)
Copiez `server/luzor_relay.py` sur votre VPS (ex. `/opt/luzor/luzor_relay.py`), puis testez :
```bash
python3 /opt/luzor/luzor_relay.py
```
Test santé HTTP :
```bash
curl http://127.0.0.1:8765/health
```

## 2. Service Systemd (plafonné à 64 Mo de RAM)
Créez `/etc/systemd/system/luzor-relay.service` :
```ini
[Unit]
Description=LUZOR Online Relay v1
After=network.target

[Service]
ExecStart=/usr/bin/python3 /opt/luzor/luzor_relay.py
Environment=LUZOR_HOST=127.0.0.1
Environment=LUZOR_PORT=8765
Environment=LUZOR_MAX_ROOMS=24
Restart=always
MemoryMax=64M
CPUQuota=25%

[Install]
WantedBy=multi-user.target
```
Activez-le :
```bash
sudo systemctl daemon-reload
sudo systemctl enable --now luzor-relay
```

## 3. Proxy Nginx HTTPS / WSS (recommandé pour Desktop + Web/Mobile)
```nginx
location /luzor-ws {
    proxy_pass http://127.0.0.1:8765;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host $host;
    proxy_read_timeout 120s;
}
```
Dans LUZOR, il suffira d'entrer `wss://votre-domaine.com/luzor-ws` (ou `ws://IP_VPS:8765` si port ouvert directement).
