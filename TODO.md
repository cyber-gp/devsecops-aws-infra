# Vuln-Bank (Terraform + TFC + GitHub Actions) - Implementation Tracker

## Phase 1 — Domain / ACM deployment reliability
- [ ] Confirm current operational workflow: **TFC apply #1 → delegate registrar NS → wait propagation → TFC apply #2**
- [ ] Ensure `docs/vuln-bank-setup.md` clearly states how TFC behaves when ACM validation waits/polls during the first apply
- [ ] Decide whether to implement a Terraform mitigation:
  - [ ] Option A (no code change): rely on two-stage applies only
  - [ ] Option B (code change): make ACM validation waiting optional / staged (e.g., variable gating `aws_acm_certificate_validation`)

## Phase 2 — GitHub Actions deploy pipeline hardening
- [ ] Add retries/backoff around `aws ssm send-command` in `.github/workflows/vuln-bank-deploy.yml` to handle SSM registration delays
- [ ] Validate IAM/OIDC trust works for the intended GitHub repo (`github_repository` matches the running repo)

## Phase 3 — Reduce fragile coupling
- [ ] Update `terraform/vuln-bank/github-oidc.tf` to avoid hard-coding the **EC2 instance id** in the GitHub deploy role policy
  - [ ] Prefer instance tag-based scoping (e.g., allow SSM send-command for instances with `DeployTarget=vuln-bank`)

## Phase 4 — Final verification checklist (after implementation)
- [ ] ACM certificate status: `ISSUED`
- [ ] Registrar delegated NS == `route53_nameservers` output
- [ ] ALB HTTPS listener is present and forwards to healthy targets
- [ ] GitHub Actions deploy updates container successfully via SSM
- [ ] App `/healthz` passes
