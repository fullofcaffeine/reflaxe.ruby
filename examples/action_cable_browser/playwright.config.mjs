import { defineConfig, devices } from '@playwright/test'

// `build-e2e.hxml` writes the browser test here.
export default defineConfig({
  testDir: '../../test/.generated/action_cable_browser/e2e',
  outputDir: '../../test/.generated/action_cable_browser/test-results',
  reporter: 'list',
  use: { ...devices['Desktop Chrome'], baseURL: process.env.BASE_URL },
})
