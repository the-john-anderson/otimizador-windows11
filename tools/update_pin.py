#!/usr/bin/env python3
"""Fixa uma versão do projeto: grava no install.ps1 o repositório, a tag e o SHA-256 do script principal.

Equivalente ao tools/Update-Pin.ps1 para Linux/macOS (onde o host não tem PowerShell).
Rode sempre que o Invoke-Win11CeleronStudy.ps1 mudar, antes do commit e da tag.
"""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from pathlib import Path

URL_PATTERN = re.compile(
    r"raw\.githubusercontent\.com/([^/\s)'\"]+)/([^/\s)'\"]+)/(main|v\d+\.\d+\.\d+)/install\.ps1"
)


def set_pin_line(text: str, name: str, value: str) -> str:
    pattern = re.compile(rf"(?m)^(\s*\${re.escape(name)}\s*=\s*)'[^']*'")
    match = pattern.search(text)
    if not match:
        raise ValueError(f"Linha ${name} não encontrada em install.ps1.")
    return text[: match.start()] + f"{match.group(1)}'{value}'" + text[match.end() :]


def update_urls(text: str, new_repo: str, new_tag: str) -> str:
    def replace(match: re.Match[str]) -> str:
        ref = "main" if match.group(3) == "main" else new_tag
        return f"raw.githubusercontent.com/{new_repo}/{ref}/install.ps1"

    return URL_PATTERN.sub(replace, text)


def validate_and_hash_main(main_path: Path) -> str:
    data = main_path.read_bytes()
    if not data.startswith(b"\xef\xbb\xbf"):
        raise ValueError(
            "Invoke-Win11CeleronStudy.ps1 precisa estar em UTF-8 com BOM "
            "(o Windows PowerShell 5.1 lê o arquivo errado sem ele)."
        )
    bare_lf = data.count(b"\n") - data.count(b"\r\n")
    if bare_lf > 0:
        raise ValueError(
            f"Invoke-Win11CeleronStudy.ps1 tem {bare_lf} quebra(s) de linha só com LF: "
            "converta tudo para CRLF."
        )
    return hashlib.sha256(data).hexdigest().upper()


def write_utf8_lf(path: Path, text: str) -> None:
    normalized = text.replace("\r\n", "\n").replace("\r", "\n")
    path.write_bytes(normalized.encode("utf-8"))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Grava repositório, tag e SHA-256 em install.ps1 e atualiza as URLs do README.md."
    )
    parser.add_argument(
        "--tag", required=True, help="Nome da versão no formato vX.Y.Z (ex.: v1.0.0)."
    )
    parser.add_argument(
        "--repo",
        help="Repositório no formato usuario/repositorio. Se omitido, mantém o que já está gravado.",
    )
    args = parser.parse_args(argv)

    if not re.fullmatch(r"v\d+\.\d+\.\d+", args.tag):
        parser.error("--tag deve seguir o formato vX.Y.Z (ex.: v1.0.0).")
    if args.repo and not re.fullmatch(r"[A-Za-z0-9._-]+/[A-Za-z0-9._-]+", args.repo):
        parser.error("--repo deve seguir o formato usuario/repositorio.")

    root = Path(__file__).resolve().parent.parent
    main_path = root / "Invoke-Win11CeleronStudy.ps1"
    installer_path = root / "install.ps1"
    readme_path = root / "README.md"

    sha = validate_and_hash_main(main_path)
    inst_text = installer_path.read_bytes().decode("utf-8")

    repo = args.repo
    if not repo:
        m = re.search(r"(?m)^\s*\$GitHubRepo\s*=\s*'([^']*)'", inst_text)
        if not m:
            raise ValueError("Linha $GitHubRepo não encontrada em install.ps1.")
        repo = m.group(1)

    inst_text = set_pin_line(inst_text, "GitHubRepo", repo)
    inst_text = set_pin_line(inst_text, "PinnedRef", args.tag)
    inst_text = set_pin_line(inst_text, "ScriptSha256", sha)
    inst_text = update_urls(inst_text, repo, args.tag)
    write_utf8_lf(installer_path, inst_text)

    if readme_path.is_file():
        readme_text = readme_path.read_bytes().decode("utf-8")
        write_utf8_lf(readme_path, update_urls(readme_text, repo, args.tag))

    print(f"Repositório : {repo}")
    print(f"Versão      : {args.tag}")
    print(f"SHA-256     : {sha}")
    print("")
    print("Próximos passos:")
    print(f'  git add -A && git commit -m "release: {args.tag}"')
    print(f'  git tag -a {args.tag} -m "{args.tag}"')
    print("  git push origin main --follow-tags")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"ERRO: {exc}", file=sys.stderr)
        raise SystemExit(1)
