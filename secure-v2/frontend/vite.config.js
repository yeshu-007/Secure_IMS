import { defineConfig, loadEnv } from 'vite';

export default defineConfig(({mode}) => {
  const {IMS_API_PROXY_TARGET} = loadEnv(mode, process.cwd(), 'IMS_');
  return {
    server: {
      host: '127.0.0.1',
      port: 5173,
      strictPort: true,
      proxy: {'/api': IMS_API_PROXY_TARGET || 'http://127.0.0.1:5000'},
      headers: {
        'Content-Security-Policy': "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; connect-src 'self' ws://127.0.0.1:5173; frame-ancestors 'none'; object-src 'none'; base-uri 'self'",
        'X-Frame-Options': 'DENY',
        'X-Content-Type-Options': 'nosniff',
        'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
      },
    },
  };
});
