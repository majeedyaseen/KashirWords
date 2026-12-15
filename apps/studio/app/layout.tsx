import type { Metadata } from "next";

import "./globals.css";

export const metadata: Metadata = {
  title: { default: "Kashir Words Studio", template: "%s · Kashir Words Studio" },
  description: "Internal content management for Kashir Words.",
  robots: { index: false, follow: false },
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" className="h-full antialiased">
      <body className="min-h-full">{children}</body>
    </html>
  );
}
