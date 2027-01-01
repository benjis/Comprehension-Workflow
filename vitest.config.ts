import { configDefaults, defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    exclude: [...configDefaults.exclude, ".stryker-tmp/**", ".cw/**"],
    clearMocks: true,
    restoreMocks: true,
    unstubEnvs: true,
  },
});
