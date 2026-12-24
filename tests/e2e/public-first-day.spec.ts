import { expect, test } from "@playwright/test";

const publicRoutes = [
  { path: "/", heading: /own the details/i },
  { path: "/login", heading: /your property workspace/i },
  { path: "/signup", heading: /access by invitation/i },
  { path: "/forgot-password", heading: /reset your password/i },
  { path: "/update-password", heading: /choose a new password/i },
  { path: "/privacy", heading: /privacy/i },
  { path: "/terms", heading: /terms/i },
];

test.describe("PropertyOS public access and first-day entry points", () => {
  for (const route of publicRoutes) {
    test(`loads ${route.path} without a server or client error`, async ({ page }) => {
      const pageErrors: string[] = [];
      page.on("pageerror", error => pageErrors.push(error.message));
      const response = await page.goto(route.path);
      expect(response, `${route.path} should return a document response`).not.toBeNull();
      expect(response!.status(), `${route.path} HTTP status`).toBeLessThan(400);
      await expect(page.locator("h1").first()).toBeVisible();
      await expect(page.locator("h1").first()).toContainText(route.heading);
      await expect(page.locator("body")).not.toContainText("Application error");
      expect(pageErrors, `${route.path} browser errors`).toEqual([]);
    });
  }

  test("homepage exposes clear sign-in, invitation and legal navigation", async ({ page }) => {
    await page.goto("/");
    await expect(page.getByRole("link", { name: /sign in/i }).first()).toHaveAttribute("href", "/login");
    await expect(page.getByRole("link", { name: /create your account/i }).first()).toHaveAttribute("href", "/signup");
    await expect(page.getByRole("link", { name: /privacy policy/i })).toHaveAttribute("href", "/privacy");
    await expect(page.getByRole("link", { name: /terms of use/i })).toHaveAttribute("href", "/terms");
    await expect(page.getByRole("navigation", { name: /main navigation/i })).toBeVisible();
  });

  test("mobile homepage navigation remains usable", async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    await page.goto("/");
    const toggle = page.getByRole("button", { name: /toggle navigation/i });
    await expect(toggle).toBeVisible();
    await toggle.click();
    await expect(page.getByRole("navigation", { name: /main navigation/i })).toBeVisible();
    await expect(page.getByRole("navigation").getByRole("link", { name: /sign in/i })).toBeVisible();
  });

  test("login form has labelled fields, password visibility control and recovery link", async ({ page }) => {
    await page.goto("/login");
    await expect(page.getByLabel("Email address")).toBeVisible();
    const password = page.getByLabel("Password");
    await expect(password).toHaveAttribute("type", "password");
    await page.getByRole("button", { name: "Show password" }).click();
    await expect(password).toHaveAttribute("type", "text");
    await page.getByRole("button", { name: "Hide password" }).click();
    await expect(password).toHaveAttribute("type", "password");
    await expect(page.getByRole("link", { name: /forgot password/i })).toHaveAttribute("href", "/forgot-password");
  });

  test("forgot-password form validates email locally without sending a real email", async ({ page }) => {
    await page.goto("/forgot-password");
    const email = page.getByLabel("Email address");
    await expect(email).toBeVisible();
    await expect(email).toHaveAttribute("type", "email");
    await expect(page.getByRole("button", { name: /send password reset link/i })).toBeDisabled();
    await email.fill("not-an-email");
    await page.getByRole("button", { name: /send password reset link/i }).click();
    await expect(email).toHaveAttribute("type", "email");
    await expect(page.getByRole("link", { name: /back to sign in/i })).toHaveAttribute("href", "/login");
  });

  test("expired password-reset sessions explain recovery instead of a blank screen", async ({ page }) => {
    await page.goto("/update-password");
    await expect(page.getByRole("heading", { name: /choose a new password/i })).toBeVisible();
    await expect(page.getByText(/invalid or has expired|verifying your secure recovery session/i)).toBeVisible();
    await expect(page.getByRole("link", { name: /request another reset link/i })).toHaveAttribute("href", "/forgot-password");
  });

  test("invitation-only signup explains how to obtain access", async ({ page }) => {
    await page.goto("/signup");
    await expect(page.getByText(/limited pilot group/i)).toBeVisible();
    await expect(page.getByRole("link", { name: /sign in to propertyos/i })).toHaveAttribute("href", "/login");
  });

  test("health endpoint returns only a safe liveness response", async ({ request }) => {
    const response = await request.get("/api/health");
    expect(response.status()).toBe(200);
    const body = await response.json();
    expect(body.status).toBe("ok");
    expect(body.service).toBe("propertyos-ai-web");
    expect(JSON.stringify(body)).not.toMatch(/service.role|secret|tenant|email/i);
  });

  test("robots and sitemap expose public pages but not private application routes", async ({ request }) => {
    const robots = await request.get("/robots.txt");
    expect(robots.status()).toBe(200);
    const robotsText = await robots.text();
    expect(robotsText).toContain("Sitemap:");
    expect(robotsText).toContain("/dashboard/");
    expect(robotsText).toContain("/api/");

    const sitemap = await request.get("/sitemap.xml");
    expect(sitemap.status()).toBe(200);
    const sitemapText = await sitemap.text();
    expect(sitemapText).toContain("https://propertyosai.cc.cd/");
    expect(sitemapText).toContain("https://propertyosai.cc.cd/privacy");
    expect(sitemapText).toContain("https://propertyosai.cc.cd/terms");
    expect(sitemapText).not.toContain("/dashboard");
  });
});
