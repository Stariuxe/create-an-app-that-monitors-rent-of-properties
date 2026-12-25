import type { MetadataRoute } from "next";

const site = "https://propertyosai.cc.cd";

export default function sitemap(): MetadataRoute.Sitemap {
  return [
    {
      url: site,
      changeFrequency: "weekly",
      priority: 1,
    },
    {
      url: `${site}/privacy`,
      changeFrequency: "yearly",
      priority: 0.3,
    },
    {
      url: `${site}/terms`,
      changeFrequency: "yearly",
      priority: 0.3,
    },
  ];
}
