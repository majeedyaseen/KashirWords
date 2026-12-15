import type { Metadata } from "next";
import { Suspense } from "react";

import { MockModeBanner } from "@/components/shell/mock-mode-banner";

import "./globals.css";

export const metadata: Metadata = {
  title: { default: "Kashir Words Studio", template: "%s · Kashir Words Studio" },
  description: "Internal content management for Kashir Words.",
  robots: { index: false, follow: false },
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" className="h-full antialiased">
      <body className="min-h-full">
        <Suspense fallback={null}>
          <MockModeBanner />
        </Suspense>
        {children}
      </body>
    </html>
  );
}
