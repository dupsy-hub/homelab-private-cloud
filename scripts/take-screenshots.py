#!/usr/bin/env python3
"""Takes pictures of the logins, the way a person sees them in a browser.

Runs on the test machine: take-screenshots.py FOLDER
The browser reaches the servers through the SOCKS proxy on 127.0.0.1:1081.
"""

import pathlib
import sys

from playwright.sync_api import sync_playwright

AUTH = "https://auth.home.arpa"
GRAFANA = "https://grafana.home.arpa"
PROXMOX = "https://pve.home.arpa:8006"
WAIT = 60_000  # milliseconds

folder = pathlib.Path(sys.argv[1])
folder.mkdir(parents=True, exist_ok=True)


def secret(name):
    for line in open("work/secrets/passwords.yml", encoding="utf-8"):
        key, _, value = line.rstrip("\n").partition(": ")
        if key == name:
            return value
    raise KeyError(name)


def picture(page, name):
    try:
        page.wait_for_load_state("networkidle", timeout=15_000)
    except Exception:  # pylint: disable=broad-except
        pass  # some pages keep asking for updates; take the picture anyway
    page.wait_for_timeout(2000)  # let the pages finish drawing
    page.screenshot(path=folder / f"{name}.png", full_page=True)
    print(f"took {name}")


def authentik_log_in(page, user, password, picture_name=None):
    """Fills in Authentik's two login steps: user name, then password.

    The first step also holds a hidden password box for password managers, so
    each box is looked for inside its own step.
    """
    step = page.locator("ak-stage-identification")
    step.locator('input[name="uidField"]').fill(user, timeout=WAIT)
    if picture_name:
        picture(page, picture_name)
    step.locator('button[type="submit"]').click()
    step = page.locator("ak-stage-password")
    step.locator('input[name="password"]').fill(password, timeout=WAIT)
    step.locator('button[type="submit"]').click()


def proxmox_open_login(page, picture_name=None):
    """Opens Proxmox and starts its Authentik login, the default one."""
    page.goto(PROXMOX)
    button = page.get_by_text("Login (OpenID redirect)")
    button.wait_for(timeout=WAIT)
    if picture_name:
        picture(page, picture_name)
    button.click()


def close_subscription_notice(page):
    try:
        page.get_by_role("button", name="OK").click(timeout=10_000)
    except Exception:  # pylint: disable=broad-except
        pass


def new_page(browser):
    page = browser.new_context(ignore_https_errors=True, viewport={"width": 1440, "height": 900}).new_page()
    pages.append(page)
    return page


def demo_user(browser):
    page = new_page(browser)
    page.goto(GRAFANA)  # Grafana sends new visitors straight to Authentik
    authentik_log_in(page, "demo", secret("authentik_demo_password"), "01-authentik-login")
    page.wait_for_url(f"{GRAFANA}/**", timeout=WAIT, wait_until="commit")
    picture(page, "02-grafana-as-demo")
    page.goto(f"{GRAFANA}/profile")
    picture(page, "03-grafana-demo-is-editor")
    page.goto(f"{AUTH}/if/user/")
    picture(page, "04-authentik-apps-of-demo")
    proxmox_open_login(page)
    page.get_by_text("Request has been denied").wait_for(timeout=WAIT)
    picture(page, "05-proxmox-refuses-demo")


def admin_user(browser):
    page = new_page(browser)
    proxmox_open_login(page, "06-proxmox-login")
    authentik_log_in(page, "akadmin", secret("authentik_admin_password"))
    page.wait_for_url(f"{PROXMOX}/**", timeout=WAIT, wait_until="commit")
    page.get_by_text("Datacenter").first.wait_for(timeout=WAIT)
    close_subscription_notice(page)
    picture(page, "07-proxmox-as-akadmin")
    page.get_by_text("(identity)").first.click(timeout=WAIT)
    close_subscription_notice(page)
    picture(page, "08-proxmox-both-containers")
    page.goto(f"{AUTH}/if/admin/#/core/applications")
    picture(page, "09-authentik-applications")
    page.goto(GRAFANA)  # already logged in to Authentik, so no questions
    page.wait_for_url(f"{GRAFANA}/**", timeout=WAIT, wait_until="commit")
    page.goto(f"{GRAFANA}/profile")
    picture(page, "10-grafana-akadmin-is-admin")


failed = []
pages = []
with sync_playwright() as playwright:
    browser = playwright.chromium.launch(proxy={"server": "socks5://127.0.0.1:1081"})
    for run in (demo_user, admin_user):
        try:
            run(browser)
        except Exception as error:  # pylint: disable=broad-except
            print(f"FAILED in {run.__name__} at {pages[-1].url}: {error}", file=sys.stderr)
            failed.append(run.__name__)
            try:
                pages[-1].screenshot(path=folder / f"failed-{run.__name__}.png", timeout=WAIT)
            except Exception as picture_error:  # pylint: disable=broad-except
                print(f"no picture of the failure: {picture_error}", file=sys.stderr)
    browser.close()

sys.exit(1 if failed else 0)
