import { cn } from "@/lib/utils/cn";

/** Determinate progress bar (0–1) with an accessible name and value. */
export function Progress({
  value,
  label,
  className,
}: {
  value: number;
  label: string;
  className?: string;
}) {
  const percent = Math.round(Math.min(Math.max(value, 0), 1) * 100);
  return (
    <div
      role="progressbar"
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={percent}
      aria-valuetext={`${percent}%`}
      className={cn("h-2 w-full overflow-hidden rounded-full bg-ink-100", className)}
    >
      <div className="h-full bg-ink-900 transition-[width]" style={{ width: `${percent}%` }} />
    </div>
  );
}
