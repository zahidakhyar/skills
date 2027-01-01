---
name: datatable-tanstack
description: Use when building, extending or debugging a data table in a React/Next.js project that already has `@tanstack/react-table` v8 in package.json, with shadcn/ui Table components and TanStack Query — sorting, filtering, pagination, row selection, server-side operations. Not for a plain shadcn/ui `Table` with no such needs, and not for TanStack Table v9.
---

# DataTable: TanStack Table + shadcn/ui + TanStack Query

## Overview

For projects already on `@tanstack/react-table` v8; do not add the library just to follow this skill, and check `package.json` first, since v9 has a different API. Here data tables use `@tanstack/react-table` for state & logic, shadcn/ui `Table*` primitives for accessible markup, and `@tanstack/react-query` for async data fetching. Follow SOLID principles — each concern lives in its own layer.

## Layer Architecture (SOLID)

```
lib/schemas/[feature].ts          →  Zod schema + TypeScript type (SRP)
lib/hooks/use-[feature]-columns.tsx →  Column definitions (SRP + OCP)
lib/hooks/use-[feature]-table.ts  →  Table state & logic (SRP)
lib/queries/[feature].ts          →  Query functions + queryKeys (SRP)
components/[feature]/DataTable.tsx →  Render only — Table + controls (SRP)
components/[feature]/columns.tsx  →  Column cell renderers (SRP)
```

Never mix data-fetching, column logic, and rendering in one file.

---

## Required Stack

| Concern | Library |
|---|---|
| Table logic & state | `@tanstack/react-table` |
| Async data | `@tanstack/react-query` |
| UI primitives | shadcn/ui `Table`, `TableHeader`, `TableBody`, `TableRow`, `TableHead`, `TableCell` |
| Pagination UI | shadcn/ui `Button` + lucide icons |
| Filtering UI | shadcn/ui `Input` |
| Schema / types | `zod` |
| Feedback | `sonner` |

---

## Step 1 — Define Schema & Type (SRP)

```ts
// lib/schemas/user.ts
import { z } from "zod";

export const userSchema = z.object({
  id: z.string(),
  name: z.string(),
  email: z.string().email(),
  role: z.enum(["admin", "user"]),
  createdAt: z.string().datetime(),
});

export type User = z.infer<typeof userSchema>;
```

---

## Step 2 — Query Layer (SRP)

```ts
// lib/queries/users.ts
import type { User } from "@/lib/schemas/user";

export const userQueryKeys = {
  all: ["users"] as const,
  list: (params: UserQueryParams) => ["users", "list", params] as const,
};

export type UserQueryParams = {
  page: number;
  pageSize: number;
  search?: string;
  sortBy?: string;
  sortDir?: "asc" | "desc";
};

export type PaginatedResponse<T> = {
  data: T[];
  totalCount: number;
  pageCount: number;
};

export const fetchUsers = async (
  params: UserQueryParams
): Promise<PaginatedResponse<User>> => {
  const url = new URL("/api/users", window.location.origin);
  Object.entries(params).forEach(([k, v]) => {
    if (v !== undefined) url.searchParams.set(k, String(v));
  });
  const res = await fetch(url.toString());
  if (!res.ok) throw new Error("Failed to fetch users");
  return res.json();
};
```

---

## Step 3 — Column Definitions (SRP + OCP)

Column definitions are data + accessors only. Cell renderers belong here too.

```tsx
// components/users/columns.tsx
"use client";

import type { User } from "@/lib/schemas/user";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import type { ColumnDef } from "@tanstack/react-table";
import { ArrowUpDown } from "lucide-react";

export const userColumns: ColumnDef<User>[] = [
  {
    id: "select",
    header: ({ table }) => (
      <input
        type="checkbox"
        checked={table.getIsAllPageRowsSelected()}
        onChange={table.getToggleAllPageRowsSelectedHandler()}
        aria-label="Select all rows"
        className="cursor-pointer"
      />
    ),
    cell: ({ row }) => (
      <input
        type="checkbox"
        checked={row.getIsSelected()}
        onChange={row.getToggleSelectedHandler()}
        aria-label={`Select row ${row.id}`}
        className="cursor-pointer"
      />
    ),
    enableSorting: false,
    enableHiding: false,
  },
  {
    accessorKey: "name",
    header: ({ column }) => (
      <Button
        variant="ghost"
        onClick={() => column.toggleSorting(column.getIsSorted() === "asc")}
        className="-ml-3"
        aria-label="Sort by name"
      >
        Name
        <ArrowUpDown className="ml-2 size-4" aria-hidden="true" />
      </Button>
    ),
    cell: ({ getValue }) => (
      <span className="font-medium">{getValue<string>()}</span>
    ),
  },
  {
    accessorKey: "email",
    header: "Email",
  },
  {
    accessorKey: "role",
    header: "Role",
    cell: ({ getValue }) => (
      <Badge variant={getValue<string>() === "admin" ? "default" : "secondary"}>
        {getValue<string>()}
      </Badge>
    ),
  },
  {
    accessorKey: "createdAt",
    header: "Created",
    cell: ({ getValue }) =>
      new Date(getValue<string>()).toLocaleDateString("id-ID"),
    enableColumnFilter: false,
  },
];
```

---

## Step 4 — Table Hook (SRP)

All `useReactTable` config lives here. The component only calls this hook.

```ts
// lib/hooks/use-users-table.ts
"use client";

import { useState } from "react";
import {
  getCoreRowModel,
  getSortedRowModel,
  useReactTable,
  type OnChangeFn,
  type SortingState,
  type RowSelectionState,
} from "@tanstack/react-table";
import { useQuery } from "@tanstack/react-query";
import { userColumns } from "@/components/users/columns";
import { fetchUsers, userQueryKeys } from "@/lib/queries/users";

export const useUsersTable = () => {
  const [page, setPage] = useState(0);
  const [pageSize] = useState(10);
  const [sorting, setSorting] = useState<SortingState>([]);
  const [globalFilter, setGlobalFilter] = useState("");
  const [rowSelection, setRowSelection] = useState<RowSelectionState>({});

  const handleGlobalFilterChange = (value: string) => {
    setGlobalFilter(value);
    setPage(0);
  };

  const handleSortingChange: OnChangeFn<SortingState> = (updater) => {
    setSorting(updater);
    setPage(0);
  };

  const queryParams = {
    page,
    pageSize,
    search: globalFilter || undefined,
    sortBy: sorting[0]?.id,
    sortDir: sorting[0]?.desc ? ("desc" as const) : ("asc" as const),
  };

  const { data, isLoading, isError } = useQuery({
    queryKey: userQueryKeys.list(queryParams),
    queryFn: () => fetchUsers(queryParams),
    placeholderData: (prev) => prev, // keep previous page during refetch
  });

  const table = useReactTable({
    data: data?.data ?? [],
    columns: userColumns,
    getRowId: (row) => row.id,
    pageCount: data?.pageCount ?? -1,
    state: { sorting, globalFilter, rowSelection, pagination: { pageIndex: page, pageSize } },
    onSortingChange: handleSortingChange,
    onGlobalFilterChange: handleGlobalFilterChange,
    onRowSelectionChange: setRowSelection,
    onPaginationChange: (updater) => {
      const next = typeof updater === "function"
        ? updater({ pageIndex: page, pageSize })
        : updater;
      setPage(next.pageIndex);
    },
    getCoreRowModel: getCoreRowModel(),
    getSortedRowModel: getSortedRowModel(),
    manualPagination: true,
    manualSorting: true,
    manualFiltering: true,
  });

  return {
    table,
    isLoading,
    isError,
    globalFilter,
    setGlobalFilter: handleGlobalFilterChange,
    selectedCount: Object.keys(rowSelection).length,
  };
};
```

---

## Step 5 — DataTable Component (SRP — render only)

```tsx
// components/users/DataTable.tsx
"use client";

import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { flexRender } from "@tanstack/react-table";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { useUsersTable } from "@/lib/hooks/use-users-table";

const UserDataTable = () => {
  const { table, isLoading, isError, globalFilter, setGlobalFilter, selectedCount } =
    useUsersTable();

  if (isError) return <p className="text-destructive">Failed to load data.</p>;

  return (
    <div className="space-y-4">
      {/* Toolbar */}
      <div className="flex items-center justify-between gap-2">
        <Input
          placeholder="Search..."
          value={globalFilter}
          onChange={(e) => setGlobalFilter(e.target.value)}
          className="max-w-sm"
          aria-label="Search table"
        />
        {selectedCount > 0 && (
          <span className="text-sm text-muted-foreground" aria-live="polite">
            {selectedCount} row(s) selected
          </span>
        )}
      </div>

      {/* Table */}
      <div className="rounded-md border">
        <Table>
          <TableHeader>
            {table.getHeaderGroups().map((headerGroup) => (
              <TableRow key={headerGroup.id}>
                {headerGroup.headers.map((header) => (
                  <TableHead key={header.id} colSpan={header.colSpan}>
                    {header.isPlaceholder
                      ? null
                      : flexRender(header.column.columnDef.header, header.getContext())}
                  </TableHead>
                ))}
              </TableRow>
            ))}
          </TableHeader>
          <TableBody>
            {isLoading ? (
              Array.from({ length: 5 }).map((_, i) => (
                <TableRow key={i}>
                  {table.getAllColumns().map((col) => (
                    <TableCell key={col.id}>
                      <Skeleton className="h-5 w-full" />
                    </TableCell>
                  ))}
                </TableRow>
              ))
            ) : table.getRowModel().rows.length === 0 ? (
              <TableRow>
                <TableCell
                  colSpan={table.getAllColumns().length}
                  className="h-24 text-center text-muted-foreground"
                >
                  No results found.
                </TableCell>
              </TableRow>
            ) : (
              table.getRowModel().rows.map((row) => (
                <TableRow
                  key={row.id}
                  data-state={row.getIsSelected() ? "selected" : undefined}
                  aria-selected={row.getIsSelected()}
                >
                  {row.getVisibleCells().map((cell) => (
                    <TableCell key={cell.id}>
                      {flexRender(cell.column.columnDef.cell, cell.getContext())}
                    </TableCell>
                  ))}
                </TableRow>
              ))
            )}
          </TableBody>
        </Table>
      </div>

      {/* Pagination */}
      <div className="flex items-center justify-between">
        <p className="text-sm text-muted-foreground">
          Page {table.getState().pagination.pageIndex + 1} of{" "}
          {table.getPageCount() === -1 ? "..." : table.getPageCount()}
        </p>
        <div className="flex gap-2">
          <Button
            variant="outline"
            size="sm"
            onClick={() => table.previousPage()}
            disabled={!table.getCanPreviousPage()}
            aria-label="Previous page"
          >
            <ChevronLeft className="size-4" aria-hidden="true" />
          </Button>
          <Button
            variant="outline"
            size="sm"
            onClick={() => table.nextPage()}
            disabled={!table.getCanNextPage()}
            aria-label="Next page"
          >
            <ChevronRight className="size-4" aria-hidden="true" />
          </Button>
        </div>
      </div>
    </div>
  );
};

export default UserDataTable;
```

---

## Client-Side Mode (no server / static data)

When no server pagination is needed, remove `manual*` flags and add client-side row models:

```ts
import {
  getCoreRowModel,
  getFilteredRowModel,
  getPaginationRowModel,
  getSortedRowModel,
} from "@tanstack/react-table";

const table = useReactTable({
  data,       // full array passed in
  columns,
  getCoreRowModel: getCoreRowModel(),
  getFilteredRowModel: getFilteredRowModel(),
  getPaginationRowModel: getPaginationRowModel(),
  getSortedRowModel: getSortedRowModel(),
  // No manualPagination / manualSorting / manualFiltering
});
```

---

## Column Visibility Toggle (OCP — extend without modifying core)

```tsx
// Drop-in toolbar addition — no change to DataTable core
import {
  DropdownMenu, DropdownMenuCheckboxItem,
  DropdownMenuContent, DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { Settings2 } from "lucide-react";

const ColumnVisibilityToggle = ({ table }: { table: Table<unknown> }) => (
  <DropdownMenu>
    <DropdownMenuTrigger asChild>
      <Button variant="outline" size="sm" aria-label="Toggle columns">
        <Settings2 className="size-4" aria-hidden="true" /> Columns
      </Button>
    </DropdownMenuTrigger>
    <DropdownMenuContent align="end">
      {table
        .getAllColumns()
        .filter((col) => col.getCanHide())
        .map((col) => (
          <DropdownMenuCheckboxItem
            key={col.id}
            checked={col.getIsVisible()}
            onCheckedChange={(value) => col.toggleVisibility(!!value)}
          >
            {col.id}
          </DropdownMenuCheckboxItem>
        ))}
    </DropdownMenuContent>
  </DropdownMenu>
);
```

---

## SOLID Checklist

| Principle | Rule |
|---|---|
| **S** — SRP | One file per concern: schema, query, columns, hook, component |
| **O** — OCP | Add columns / toolbar actions without touching core DataTable |
| **L** — LSP | Column `ColumnDef<T>` types must be substitutable — no `any` |
| **I** — ISP | Hook exposes only what the component needs (no leaky internal state) |
| **D** — DIP | DataTable depends on the `table` instance abstraction, not fetch internals |

---

## Common Mistakes

| Mistake | Fix |
|---|---|
| Fetching inside the DataTable component | Move to `useQuery` in the custom hook |
| Column definitions inside component render | Extract to `columns.tsx` — stable reference prevents re-renders |
| Row selection without `getRowId` | Set `getRowId: (row) => row.id`, or the selection follows the row index across pages |
| Bulk action on `table.getSelectedRowModel()` with `manualPagination` | It only holds loaded rows. Use the ids in `Object.keys(rowSelection)`, or clear the selection when the filter changes |
| Search or sort that keeps the current page | Reset `page` to 0 in both handlers; `manualPagination` disables the automatic reset |
| `manualPagination: true` without `pageCount` | Always pass `pageCount` from server response |
| Forgetting `placeholderData: (prev) => prev` | Users see empty flash between pages |
| `any` in `ColumnDef` | Use `ColumnDef<YourType>` and `getValue<Type>()` |
| No `aria-label` on sort buttons | Required for accessibility — always add `aria-label` |
| Calling `table.getRowModel()` before data | Gate with `isLoading` skeleton rows |
