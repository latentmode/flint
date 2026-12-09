import React from "react";

interface FlintLogoProps {
  size?: number;
  raysLit?: boolean;
  className?: string;
}

/**
 * Exact Flint logo mark: hollow rounded triangle with three warm-amber spark rays above apex.
 */
export const FlintLogo: React.FC<FlintLogoProps> = ({
  size = 20,
  raysLit = true,
  className = "",
}) => {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 100 100"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      className={className}
      aria-hidden="true"
    >
      {/* Three rounded spark rays */}
      <g
        stroke="#FA9E26"
        strokeWidth="8.6"
        strokeLinecap="round"
        opacity={raysLit ? 1 : 0.65}
      >
        <line x1="50" y1="12" x2="50" y2="29" />
        <line x1="33" y1="22.5" x2="41.5" y2="33.5" />
        <line x1="67" y1="22.5" x2="58.5" y2="33.5" />
      </g>
      {/* Hollow rounded triangle */}
      <path
        d="M50 45.5 L77.5 87.5 L22.5 87.5 Z"
        stroke="currentColor"
        strokeWidth="9"
        strokeLinejoin="round"
        strokeLinecap="round"
      />
    </svg>
  );
};
