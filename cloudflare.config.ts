import { defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "lacasadelpueblo",
    compatibilityDate: "2026-12-17",
    domains: ["lacasadelpueblo.co", "www.lacasadelpueblo.co"],
  },
});
