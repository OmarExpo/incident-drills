# Drill 06: 502 Bad Gateway after a port change

**Runs in:** Killercoda Kubernetes · **Time:** 30 min · **You'll practise:** telling 502 from 503 from 504, comparing ports across Service and container, named ports

## The story

The public API returns **502 Bad Gateway** for every request. The api pods are Running and Ready, and the Service has endpoints. Twenty minutes ago, release "api v2" went out.

```
client ──► gateway (nginx reverse proxy) ──► Service api :80 ──targetPort──► pod :???
```

## Gateway status codes, decoded

| Code | What the proxy is telling you |
|---|---|
| **502 Bad Gateway** | I reached the upstream address, but got no valid response (connection refused, or garbage) |
| **503 Service Unavailable** | I have nowhere to send it (no endpoints / no healthy upstream) |
| **504 Gateway Timeout** | The upstream accepted the connection but didn't answer in time |

## 1. Deploy

```bash
cd ~/incident-drills && git pull
kubectl apply -f drills/06-gateway-502/argocd-app.yaml
argocd app get drill-06
kubectl -n api run c --rm -i --restart=Never --image=curlimages/curl -- curl -si http://gateway/
#  -> HTTP/1.1 200 OK ... hello from api v1
```

## 2. Break it

**Laptop:** `drills/06-gateway-502/break.sh` · **Killercoda:** wait or `argocd app sync drill-06`.

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `kubectl -n api run c --rm -i --restart=Never --image=curlimages/curl -- curl -si http://gateway/` | The status code. Which row of the table above? |
| 2 | `kubectl -n api logs deploy/gateway --tail=3` | Why the proxy gave up, in its own words |
| 3 | `kubectl -n api get pods` | Are the api pods Running and Ready? |
| 4 | `kubectl -n api get endpointslices -l kubernetes.io/service-name=api` | Endpoints present? **On which port?** |
| 5 | `kubectl -n api get svc api -o yaml \| grep -A4 ports:` | port and targetPort |
| 6 | `kubectl -n api logs deploy/api --tail=3` | Which port the app says it listens on |
| 7 | `kubectl -n api run c --rm -i --restart=Never --image=curlimages/curl -- curl -s --max-time 3 http://<pod-ip>:3000/` | Test the pod directly, bypassing the Service |
| 8 | **Laptop:** `git log --oneline -3 -- drills/06-gateway-502` and `git show <sha>` | The change |

**Stop. Write your root cause.**

<details><summary>Answer</summary>

Release v2 moved the app to port 3000 (and updated `containerPort`), but the Service still sends traffic to `targetPort: 8080`. The gateway reaches the pod IP on 8080, nothing is listening there, and it gets "connection refused" → 502. Endpoints exist because the selector still matches; they just point at the wrong port.

</details>

## 4. Fix it in the right place: fix forward with a named port

The release is wanted, so don't revert it. Fix the mismatch so it can't happen again. Give the container port a **name** and let the Service use the name, so the port number lives in one place only.

**Laptop**, edit `drills/06-gateway-502/app/api.yaml`:

```yaml
          ports:
            - name: http            # add this
              containerPort: 3000
...
  ports:
    - port: 80
      targetPort: http             # was 8080
```

```bash
git commit -am "api: use named port 'http' so Service follows the container" && git push
```

Next time someone changes the container's port, the Service follows it automatically.

## 5. Verify

```bash
kubectl -n api get endpointslices -l kubernetes.io/service-name=api      # port 3000 now
kubectl -n api run c --rm -i --restart=Never --image=curlimages/curl -- curl -si http://gateway/
#  -> 200 ... hello from api v2
```

## 6. Prevent it: the CI guard

**Laptop:** `scripts/reset-drill.sh 06`, then `drills/06-gateway-502/break.sh --pr`.

`policy/service-port` fails: Service api forwards to targetPort 8080, but the pods listen on [3000], with a tip to use a named port. Close the PR. Then think: would the check have caught it if the release had changed `-listen` but *forgotten* `containerPort`? No, because `containerPort` is only documentation; the app listens wherever its config says. That's a good reason for the app to read its port from one place (an env var the manifest also uses), plus a smoke test after every deploy.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/06-$(date +%F).md`

## Interview angle

"502 from a proxy means it reached an upstream that refused or broke the connection, unlike 503, where there's no upstream at all. Endpoints existed, but on port 8080, while the app's own log said it listened on 3000. I fixed forward with a named port so the Service follows the container, and a CI check compares Service targetPorts with container ports. I'd also add a post-deploy smoke test through the gateway."
