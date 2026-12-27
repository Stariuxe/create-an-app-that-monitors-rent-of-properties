import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";

export async function middleware(request: NextRequest) {
  let response = NextResponse.next({ request });
  const path = request.nextUrl.pathname;

  // Vercel Preview currently shares the production Supabase project and
  // service-role secret. Keep every preview route read/write isolated until a
  // dedicated test Supabase project is configured.
  if (process.env.VERCEL_ENV === "preview") {
    if (path === "/preview-disabled") return response;
    if (path.startsWith("/api/")) {
      return NextResponse.json(
        { error: "Preview API access is disabled until an isolated test database is configured." },
        { status: 503, headers: { "Cache-Control": "private, no-store, max-age=0" } }
      );
    }
    return NextResponse.rewrite(new URL("/preview-disabled", request.url));
  }

  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  const isProtected =
    path.startsWith("/dashboard") ||
    path.startsWith("/business-tools") ||
    path.startsWith("/tenant-portal");

  if (!url || !key) {
    if (isProtected) {
      const redirectUrl = new URL("/login", request.url);
      redirectUrl.searchParams.set("error", "configuration");
      return NextResponse.redirect(redirectUrl);
    }
    return response;
  }

  try {
    const supabase = createServerClient(url, key, {
      cookies: {
        getAll: () => request.cookies.getAll(),
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
          response = NextResponse.next({ request });
          cookiesToSet.forEach(({ name, value, options }) => response.cookies.set(name, value, options));
        },
      },
    });

    const { data, error } = await supabase.auth.getClaims();
    const isLogin = path === "/login";

    if (isProtected && (error || !data?.claims)) {
      const redirectUrl = new URL("/login", request.url);
      redirectUrl.searchParams.set("next", path + request.nextUrl.search);
      return NextResponse.redirect(redirectUrl);
    }

    if (isLogin && data?.claims) {
      return NextResponse.redirect(new URL("/auth/complete", request.url));
    }

    return response;
  } catch {
    // Fail closed for private routes if auth verification is unavailable.
    if (isProtected) {
      const redirectUrl = new URL("/login", request.url);
      redirectUrl.searchParams.set("error", "auth_unavailable");
      return NextResponse.redirect(redirectUrl);
    }
    return response;
  }
}

export const config = {
  runtime: "nodejs",
  matcher: ["/((?!_next/|favicon.ico|robots.txt|sitemap.xml).*)"],
};
