import { AppShell } from "@/components/shell/app-shell";

export default function StudioLayout({ children }: LayoutProps<"/">) {
  return <AppShell>{children}</AppShell>;
}
